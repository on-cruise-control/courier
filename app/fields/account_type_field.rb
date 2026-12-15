require 'administrate/field/select'

class AccountTypeField < Administrate::Field::Select
  def label
    selectable_options.find { |_, value| value == data }&.first || data
  end
end
