class AddCommentReviewEmailsToAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :accounts, :comment_review_emails, :jsonb, default: []
  end
end
