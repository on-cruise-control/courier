json.location request.path
json.body do
  json.data do
    json.account_id @account.id
    json.dealership_id @account.dealership_id
    json.user_id @result.user.id
    json.name @result.user.name
    json.first_name @result.user.first_name
    json.email @result.user.email
    json.role @result.account_user.role
    json.user_type @result.account_user.user_type
    json.extension_user_id @result.account_user.extension_user_id
    json.updated_fields @result.updated_fields
  end
  json.message @message
  json.status 'success'
end
json.metadata do
  json.partial! 'platform/api/v1/dealership_users/metadata'
end
