class AgentNotifications::CommentReviewMailer < ApplicationMailer
  def negative_sentiment_notification(emails:, conversation:, customer_data: nil)
    @conversation = conversation
    @account = conversation.account
    @dealership_name = @account.name
    @customer_data = customer_data || {}
    @comment = @conversation.messages.where(message_type: :incoming).last&.content || ''

    ensure_current_account(@account)

    recipients = @account.suspended? ? super_admin_emails(@account) : emails
    recipients = exclude_unsubscribed(recipients, @account)

    return if recipients.blank? && default_bcc_emails.blank?

    @summary = conversation_summary
    @customer_name = @customer_data['name'].presence || @conversation.contact.name
    @platform_name = @conversation.inbox.platform_name
    @action_url = "#{ENV.fetch('FRONTEND_URL', nil)}/app/accounts/#{@account.id}/inbox/#{@conversation.inbox_id}" \
                  "/conversations/#{@conversation.display_id}"
    @post_url = @conversation.additional_attributes['post_url']

    add_unsubscribe_headers!
    mail(to: recipients, subject: '[Escalation] Comment Review needed', bcc: default_bcc_emails.presence)
  end

  private

  def conversation_summary
    Conversations::SummaryService.new(conversation: @conversation).perform
    @conversation.summary
  end
end
