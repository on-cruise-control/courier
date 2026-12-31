json.location request.path
json.body do
  json.data do
    json.account_id @account.id
    json.dealership_id @account.dealership_id
    json.users @account_users do |account_user|
      json.user_id account_user.user_id
      json.name account_user.user.name
      json.first_name account_user.user.first_name
      json.email account_user.user.email
      json.role account_user.role
      json.user_type account_user.user_type
      json.extension_user_id account_user.extension_user_id
    end
  end
  json.message 'Extension users retrieved successfully'
  json.status 'success'
end
json.metadata do
  json.partial! 'platform/api/v1/dealership_users/metadata'
end
