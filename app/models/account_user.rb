# == Schema Information
#
# Table name: account_users
#
#  id                       :bigint           not null, primary key
#  active_at                :datetime
#  auto_offline             :boolean          default(TRUE), not null
#  availability             :integer          default("online"), not null
#  role                     :integer          default("agent")
#  user_type                :integer          default("standard"), not null
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  account_id               :bigint
#  agent_capacity_policy_id :bigint
#  custom_role_id           :bigint
#  extension_user_id        :string
#  inviter_id               :bigint
#  user_id                  :bigint
#
# Indexes
#
#  index_account_users_on_account_id                        (account_id)
#  index_account_users_on_account_id_and_extension_user_id  (account_id,extension_user_id) UNIQUE
#  index_account_users_on_agent_capacity_policy_id          (agent_capacity_policy_id)
#  index_account_users_on_custom_role_id                    (custom_role_id)
#  index_account_users_on_user_id                           (user_id)
#  uniq_user_id_per_account_id                              (account_id,user_id) UNIQUE
#

class AccountUser < ApplicationRecord
  SESSION_ACTIVE_TIMEOUT = 2.minutes

  include AvailabilityStatusable

  belongs_to :account
  belongs_to :user
  belongs_to :inviter, class_name: 'User', optional: true
  has_many :user_daily_sessions, lambda { |account_user|
    where(account_id: account_user.account_id)
  }, class_name: 'UserDailySession', foreign_key: :user_id, primary_key: :user_id, dependent: :destroy_async

  enum role: { agent: 0, administrator: 1 }
  enum availability: { online: 0, offline: 1, busy: 2 }
  # `extension_user` members are linked to a Pressroom Auto Lister user through `extension_user_id`
  enum :user_type, { standard: 0, extension_user: 1 }, prefix: true

  accepts_nested_attributes_for :account

  after_create_commit :notify_creation, :create_notification_setting, :send_onboarding_instructions_if_confirmed
  after_destroy :notify_deletion, :remove_user_from_account
  after_save :update_presence_in_redis, if: :saved_change_to_availability?
  after_commit :notify_unread_filter_counts_changed, on: [:update, :destroy], if: :unread_filter_access_changed?

  validates :user_id, uniqueness: { scope: :account_id }
  validates :extension_user_id, uniqueness: { scope: :account_id }, allow_nil: true
  validate :extension_type_needs_extension_account, if: :user_type_extension_user?

  def create_notification_setting
    setting = user.notification_settings.new(account_id: account.id)
    setting.selected_email_flags = [:email_conversation_assignment]
    setting.selected_push_flags = [:push_conversation_assignment]
    setting.save!
  end

  def remove_user_from_account
    ::Agents::DestroyJob.perform_later(account, user)
  end

  def user_type_label
    user_type_extension_user? ? 'Extension user' : role.humanize
  end

  def permissions
    administrator? ? ['administrator'] : ['agent']
  end

  def push_event_data
    {
      id: id,
      availability: availability,
      role: role,
      user_id: user_id
    }
  end

  def record_session_activity!(timestamp = Time.current)
    UserDailySessions::RecordActivityService.new(account_user: self, timestamp: timestamp).perform
  end

  def end_session!(timestamp = Time.current)
    UserDailySessions::FinalizeService.new(account_user: self, timestamp: timestamp, end_timestamp: timestamp).perform
    update!(active_at: timestamp.in_time_zone)
  end

  def expire_stale_session!(timestamp = Time.current)
    UserDailySessions::FinalizeService.new(account_user: self, timestamp: timestamp).perform
  end

  def session_active?(timestamp = Time.current)
    active_at.present? && active_at >= timestamp - SESSION_ACTIVE_TIMEOUT
  end

  private

  def extension_type_needs_extension_account
    errors.add(:user_type, 'needs an account with the extension enabled') unless account&.extension_enabled?
  end

  def notify_creation
    Rails.configuration.dispatcher.dispatch(AGENT_ADDED, Time.zone.now, account: account)
  end

  def send_onboarding_instructions_if_confirmed
    return unless user.confirmed? && user.account_users.count == 1

    Users::OnboardingInstructionsJob.perform_later(user_id)
  end

  def notify_deletion
    Rails.configuration.dispatcher.dispatch(AGENT_REMOVED, Time.zone.now, account: account)
  end

  def update_presence_in_redis
    OnlineStatusTracker.set_status(account.id, user.id, availability)
  end

  def unread_filter_access_changed?
    destroyed? || previous_changes.key?('role') || previous_changes.key?('custom_role_id')
  end

  def notify_unread_filter_counts_changed
    ::Conversations::UnreadCounts::UserFilterNotifier.new(account: account, user: user).perform
  end
end

AccountUser.prepend_mod_with('AccountUser')
AccountUser.include_mod_with('Audit::AccountUser')
AccountUser.include_mod_with('Concerns::AccountUser')
