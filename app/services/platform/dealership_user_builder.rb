# Adds an extension user to an existing account for the platform API (Pressroom), creating the user when the email is new.
class Platform::DealershipUserBuilder
  pattr_initialize [:platform_app!, :account!, :email!, :extension_user_id!, { name: nil, first_name: nil, password: nil, role: nil }]
  attr_reader :user, :account_user, :updated_fields

  def perform
    ActiveRecord::Base.transaction do
      @user = find_or_create_user
      @account_user = save_account_user
    end
    self
  end

  def user_created?
    @user_created.present?
  end

  def account_user_created?
    @account_user_created.present?
  end

  def ignored_fields
    user_created? ? ignored_account_user_fields : ignored_user_fields + ignored_account_user_fields
  end

  private

  def find_or_create_user
    existing_user = User.from_email(email)
    return update_first_name(existing_user) if existing_user

    @user_created = true
    new_user = User.new(email: email, name: name.presence || email.to_s.split('@').first,
                        first_name: first_name.presence, password: password)
    new_user.skip_confirmation!
    new_user.save!
    platform_app.platform_app_permissibles.find_or_create_by!(permissible: new_user)
    new_user
  end

  def update_first_name(existing_user)
    return existing_user if first_name.blank? || first_name == existing_user.first_name

    existing_user.update!(first_name: first_name)
    @first_name_updated = true
    existing_user
  end

  def save_account_user
    record = account.account_users.find_or_initialize_by(user_id: user.id)
    @account_user_created = record.new_record?
    # The role is only set for new members, so this API can't change an existing member's permissions
    record.role = role.presence || :agent if record.new_record?
    record.assign_attributes(user_type: :extension_user, extension_user_id: extension_user_id)
    @updated_fields = (record.new_record? ? [] : record.changed) + (@first_name_updated ? ['first_name'] : [])
    record.save!
    record
  end

  def ignored_user_fields
    fields = []
    fields << 'name' if name.present? && name != user.name
    fields << 'password' if password.present? && !user.valid_password?(password)
    fields
  end

  def ignored_account_user_fields
    account_user_created? || role.blank? || role == account_user.role ? [] : ['role']
  end
end
