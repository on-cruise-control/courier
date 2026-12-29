class SendCommentReplyJob < ApplicationJob
  queue_as :default

  def perform(contact_inbox_id, conversation)
    Rails.logger.info '=================== SendCommentReplyJob START ==================='

    contact_inbox = ContactInbox.find_by(id: contact_inbox_id)
    unless contact_inbox
      Rails.logger.error "❌ ContactInbox not found for ID: #{contact_inbox_id}"
      return
    end

    account = contact_inbox.inbox.account
    unless account
      Rails.logger.error "❌ Account not found for ContactInbox ID: #{contact_inbox_id}"
      return
    end

    return if conversation.nil?

    reply_enabled = contact_inbox.inbox.comment_auto_reply_enabled?
    like_enabled = contact_inbox.inbox.facebook? && contact_inbox.inbox.comment_like_enabled?
    unless reply_enabled || like_enabled
      Rails.logger.info "⏸️ Comment auto reply and like disabled for inbox #{contact_inbox.inbox_id}"
      return
    end

    comment_id = conversation&.additional_attributes&.[]('comment_id')
    if comment_id.blank?
      Rails.logger.error "❌ Missing comment_id for conversation: #{conversation.id}"
      return
    end

    comment_text = conversation.messages.last&.content || ''
    post_url = conversation.additional_attributes['post_url']

    # Try to get AI generated reply from Stark
    stark_reply = Stark::CommentAnalysisService.new.analyze(comment_text, account.dealership_id, post_url, conversation)
    like_requested = stark_reply && stark_reply[:like_comment] && like_enabled
    message_content = stark_reply[:reply] if stark_reply && reply_enabled
    needs_escalation = stark_reply && stark_reply[:human_redirect]

    unless stark_reply && stark_reply[:status] == 'success' && (message_content.present? || like_requested || needs_escalation)
      Rails.logger.warn "⚠️ Stark API failed or no reply for #{conversation.additional_attributes['type']}"
      return
    end

    Rails.logger.info "🤖 AI Generated Reply from Stark (#{conversation.additional_attributes['type']}): #{message_content}"

    if needs_escalation
      label_config = label_config_for(stark_reply[:handoff_reason])
      if label_config
        ensure_label_exists(account, label_config)
        conversation.add_labels([label_config[:label]])
      end
    end

    # Trigger escalation if Stark flagged this comment for human redirect
    if needs_escalation
      Rails.logger.info "🚨 Escalation needed for conversation #{conversation.id} (reason: #{stark_reply[:handoff_reason]})"
      NegativeSentimentEscalationJob.perform_later(conversation.id, stark_reply[:handoff_reason], stark_reply[:customer_data])
    end

    # Persist stark_comment_id on the conversation so it is always retrievable
    stark_comment_id = stark_reply[:stark_comment_id]
    if stark_comment_id.present?
      conversation.update!(
        additional_attributes: conversation.additional_attributes.merge('stark_comment_id' => stark_comment_id)
      )
      Rails.logger.info " Saved stark_comment_id '#{stark_comment_id}' to conversation #{conversation.id}"
    end

    stark_message_id = stark_reply[:stark_message_id]

    # Check type of comment (Instagram or Facebook)
    case conversation.additional_attributes['type']
    when 'instagram_comments'
      send_to_instagram_page(contact_inbox, conversation, message_content, stark_comment_id, stark_message_id) if message_content.present?
    when 'facebook_comments', 'feed_comments'
      send_to_facebook_page(contact_inbox, conversation, message_content, stark_comment_id, stark_message_id) if message_content.present?
      like_facebook_comment(contact_inbox, conversation) if like_requested
    else
      Rails.logger.warn "⚠️ Unsupported comment type: #{conversation.additional_attributes['type']}"
    end
  end

  private

  def label_config_for(handoff_reason)
    reason = handoff_reason.to_s.strip.downcase
    config = ConversationHandoffService::AREA_ESCALATIONS[reason] || NegativeSentimentEscalationJob::CATEGORY_ESCALATIONS[reason]
    Rails.logger.warn "⚠️ No escalation config found for handoff_reason: #{handoff_reason.inspect}" unless config
    config
  end

  def ensure_label_exists(account, label_config)
    Label.find_or_create_by!(account: account, title: label_config[:label]) do |label|
      label.show_on_sidebar = true
      label.color = label_config[:color]
    end
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error "❌ Failed to create label '#{label_config[:label]}' for account #{account.id}: #{e.message}"
  end

  def detect_comment_language(text)
    spanish_keywords = /\b(hola|gracias|buenos|dias|lindo|tarde|noche|muy|nuevo|interesad[ao]|buen|auto|este|se|ve|excelente|grande|producto|servicio|trabajo|buena|genial|soy|eres|gusta|tengo|puedo|necesito|deseo|quiero|informacion|detalles|carro|motor|rueda|puerta|ventana|asiento|volante|freno|precio|costo|venta|comprar|vender|oferta|descuento|credito|seguro|garantia|kilometraje|usado|seminuevo|agencia|sedan|hatchback|suv|coupe|convertible|camioneta|pickup|furgoneta|deportivo|estado|condicion|optimo|impecable|danado|roto|accidentado|gps|bluetooth|camara|sensores|alarma|piel|tela|sunroof|color|rojo|azul|verde|negro|blanco|gris|plateado|amarillo|disponible|stock|reservar|cotizar|cuanto|que|como|donde|cuando|tienen|hay|km|millas|gasolina|diesel|electrico|hibrido|automatica|manual|traccion|bonito|elegante|estilo|esto|hermoso|fascina|poderoso|encanta|perfecto|tremendo|pregunta|mensaje|coche|comentario|fenomenal|magnifico|espectacular|fantastico|impresionante|increible|probar|conducir|manejar|velocidad|potencia|consumo|rendimiento|seguridad|confort|lujo|equipamiento|accesorios|llantas|faros|tecnologia|audio|sonido|piloto|crucero|control|clima|asientos|cuero|madera|carbono|edicion|especial|modelo|matricula|revision|mantenimiento|taller|mecanico|presupuesto|financiacion|entrada|cuotas|pago|contado|transferencia|documentacion|papeles|multas|deudas|historial|propietario|particular|profesional|empresa|flota|ocasion|demostracion|catalogo|ficha|tecnica|emisiones|impuesto|circulacion|terceros|robo|incendio|granizo|vidrios|responsabilidad|civil|asistencia|carretera|grua|averia|cobertura|prima|deducible|franquicia|peritaje|chasis|carroceria|pintura|oxido|chocado|reparado|original|piezas|recambios|desguace|despiece|subasta|remate|liquidacion|saldo|existencias|unidades|oportunidad|promocion|campana|rebaja|navidad|reyes|verano|invierno|temporada|outlet|adios|buenas|vale|claro|amigo|amiga|usted|nosotros|vosotros|ellos|ellas|porque|tambien|pero|aunque|entonces|ahora|despues|antes|ayer|hoy|manana|aqui|alla|alli|ese|aquel|mucho|poco|algun|ningun|siempre|nunca|todavia|ya|asi|solo|bien|mal|mas|menos|quien|cual|cuales|cuantos|cuantas|por|para|sobre|favor|ayuda|respuesta|saludos|encantado|placer)\b/ix

    english_keywords = /\b(hi|hello|thanks|thank|please|good|great|awesome|cool|car|cars|truck|suv|convertible|sedan|hatchback|miles|mile|mpg|month|months|year|years|lease|down|payment|cash|credit|warranty|price|cost|sale|buy|sell|offer|discount|information|details|how|what|which|where|when|do|does|is|are|can|could|may|might|want|need|interested|new|used|manual|automatic|hybrid|electric|gas|diesel|color|black|white|silver|blue|green|red|yellow|gray|available|stock|book|quote|deal|financing|installments|mileage|service|test|drive|speed|power|safety|comfort|luxury|features|audio|camera|sensor|leather|fabric|sunroof|control|climate|seats|wood|carbon|model|registration|maintenance|workshop|mechanic|budget|entry|papers|documents|history|owner|company|fleet|demo|catalog|specs|technical|tax|insurance|roadside|coverage|deductible|chassis|body|paint|rust|auction|clearance|outlet|bye|okay|sure|friend|because|also|but|though|then|now|after|before|yesterday|today|tomorrow|here|there|that|much|less|more|who|which|how|many|how|much)\b/i

    spanish_characters = /[áéíóúñü¿¡]/

    text_downcased = (text || '').downcase
    words = text_downcased.scan(/\b[a-záéíóúñü¿¡]+\b/)
    return :en if words.empty?

    spanish_count = words.count { |w| w.match?(spanish_keywords) } + (text_downcased.match?(spanish_characters) ? 2 : 0)
    english_count = words.count { |w| w.match?(english_keywords) }

    Rails.logger.info "🌍 Language Detection Scores (Comment Reply) => ES: #{spanish_count}, EN: #{english_count}"

    return :es if spanish_count >= english_count + 1

    :en
  end

  def send_to_facebook_page(contact_inbox, conversation, message_content, stark_comment_id = nil, stark_message_id = nil)
    channel = contact_inbox.inbox.channel
    access_token = channel.page_access_token
    app_secret_proof = calculate_app_secret_proof(GlobalConfigService.load('FB_APP_SECRET', ''), access_token)

    query = { access_token: access_token }
    query[:appsecret_proof] = app_secret_proof if app_secret_proof

    comment_id = conversation.additional_attributes['comment_id']
    url = build_facebook_url(comment_id)

    Rails.logger.info "🌐 Sending Facebook reply → URL: #{url}"

    response = post_to_facebook(url, message_content, query)
    Rails.logger.info "📩 Facebook API response: #{response.inspect}"

    if response['error'].present?
      Rails.logger.error "❌ Facebook API error: #{response['error']}"
      return
    end
    stark_bot = AgentBot.find_by(bot_type: 'stark')
    message_attrs = { stark_comment_id: stark_comment_id }.compact
    message_metadata = { stark_message_id: stark_message_id }.compact
    conversation.messages.create!(
      content: message_content,
      account: contact_inbox.inbox.account,
      inbox: contact_inbox.inbox,
      sender: stark_bot,
      message_type: :outgoing,
      source_id: response['id'] || response['message_id'],
      content_attributes: message_attrs,
      metadata: message_metadata,
      private: false
    )

    Rails.logger.info "✅ Facebook reply sent successfully for comment_id #{comment_id}"
  end

  def like_facebook_comment(contact_inbox, conversation)
    return unless contact_inbox.inbox.facebook?

    access_token = contact_inbox.inbox.channel.page_access_token
    query = { access_token: access_token, appsecret_proof: calculate_app_secret_proof(GlobalConfigService.load('FB_APP_SECRET', ''), access_token) }
    response = HTTParty.post("https://graph.facebook.com/v23.0/#{conversation.additional_attributes['comment_id']}/likes", query: query)
    Rails.logger.info "👍 Facebook like response: #{response.inspect}"
    return unless response['success'] == true

    conversation.messages.create!(
      account: contact_inbox.inbox.account,
      inbox: contact_inbox.inbox,
      message_type: :activity,
      content: 'Comment Liked on Facebook'
    )
  end

  def build_facebook_url(comment_id)
    "https://graph.facebook.com/v23.0/#{comment_id}/comments"
  end

  def post_to_facebook(url, message_text, query)
    HTTParty.post(
      url,
      headers: { 'Content-Type' => 'application/json' },
      query: query,
      body: { message: message_text }.to_json
    )
  end

  def calculate_app_secret_proof(app_secret, access_token)
    OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new('sha256'), app_secret, access_token)
  end

  # New method for Instagram reply
  def send_to_instagram_page(contact_inbox, conversation, message_content, stark_comment_id = nil, stark_message_id = nil)
    channel = contact_inbox.inbox.channel
    access_token = channel.access_token

    comment_id = conversation.additional_attributes['comment_id']
    unless comment_id
      Rails.logger.error '❌ Missing comment_id for Instagram comment'
      return
    end

    url = "https://graph.instagram.com/v23.0/#{comment_id}/replies"

    response = HTTParty.post(
      url,
      body: {
        message: message_content,
        access_token: access_token
      }
    )

    Rails.logger.info "📩 Instagram API response: #{response.inspect}"

    if response.code != 200 || response['error'].present?
      Rails.logger.error "❌ Instagram API error: #{response['error'] || response.body}"
      return
    end
    stark_bot = AgentBot.find_by(bot_type: 'stark')
    message_attrs = { stark_comment_id: stark_comment_id }.compact
    message_metadata = { stark_message_id: stark_message_id }.compact
    conversation.messages.create!(
      content: message_content,
      account: contact_inbox.inbox.account,
      inbox: contact_inbox.inbox,
      sender: stark_bot,
      message_type: :outgoing,
      source_id: response['id'] || response['message_id'],
      content_attributes: message_attrs,
      metadata: message_metadata,
      private: false
    )

    Rails.logger.info "✅ Instagram reply sent successfully for comment_id #{comment_id}"
  end
end
