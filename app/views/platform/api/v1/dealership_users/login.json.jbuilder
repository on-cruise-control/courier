json.location request.path
json.body do
  json.partial! 'devise/auth', formats: [:json], resource: @user
  json.auth @auth_headers
  json.message 'Login successful'
  json.status 'success'
end
json.metadata do
  json.partial! 'platform/api/v1/dealership_users/metadata'
end
