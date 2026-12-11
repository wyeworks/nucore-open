# frozen_string_literal: true

class ExternalServiceReceiver < ApplicationRecord
  belongs_to :external_service
  belongs_to :receiver, polymorphic: true

  validates :external_service_id, :receiver_id, :response_data, presence: true

  def show_url
    url = parsed_response_data[:show_url]
    if formio_submission?(url)
      Rails.application.routes.url_helpers.formio_submission_path(formio_url: url, receiver_id:)
    else
      url
    end
  end

  def edit_url
    url = parsed_response_data[:edit_url]
    if formio_submission?(url)
      Rails.application.routes.url_helpers.edit_formio_submission_path(formio_url: url, receiver_id:)
    else
      url
    end
  end

  def submission_urls
    parsed_response_data.values_at(:show_url, :edit_url).compact.map { |url| url.to_s.strip }.uniq
  end

  private

  def formio_submission?(url)
    URI(url).host.try(:ends_with?, "form.io")
  end

  def parsed_response_data
    JSON.parse(response_data).symbolize_keys
  rescue TypeError, JSON::ParserError
    {}
  end
end
