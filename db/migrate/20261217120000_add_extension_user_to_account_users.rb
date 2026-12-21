class AddExtensionUserToAccountUsers < ActiveRecord::Migration[7.1]
  def change
    add_column :account_users, :user_type, :integer, default: 0, null: false
    add_column :account_users, :extension_user_id, :string
    add_index :account_users, [:account_id, :extension_user_id], unique: true
  end
end
