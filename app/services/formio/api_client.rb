# frozen_string_literal: true

module Formio
  class ApiClient
    class Error < StandardError
    end

    TIMEOUT_SECONDS = 15
    SUBMISSION_PATH = %r{/submission/[^/?#]+/?\z}

    def initialize(api_key: ENV.fetch("FORMIO_API_KEY", nil), project_host: ENV.fetch("FORMIO_PROJECT_HOST", nil))
      @api_key = api_key
      @project_host = project_host.to_s.strip.downcase
    end

    def handles?(url)
      uri = parse(url)
      @api_key.present? && @project_host.present? && uri&.scheme == "https" && uri.host.to_s.downcase == @project_host
    end

    def submission_url?(url)
      handles?(url) && parse(url).path.match?(SUBMISSION_PATH)
    end

    def form_url_for(submission_url)
      uri = parse(submission_url)
      uri.path = uri.path.sub(SUBMISSION_PATH, "")
      uri.query = nil
      uri.to_s
    end

    def fetch_submission(url)
      request(Net::HTTP::Get, url)
    end

    def update_submission(url, data)
      request(Net::HTTP::Put, url, { data: })
    end

    private

    def request(request_class, url, body = nil)
      raise Error, "URL is not a submission of the configured Form.io project" unless submission_url?(url)

      uri = parse(url)
      http_request = request_class.new(uri)
      http_request["accept"] = "application/json"
      http_request["x-token"] = @api_key
      if body
        http_request["content-type"] = "application/json"
        http_request.body = body.to_json
      end

      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT_SECONDS, read_timeout: TIMEOUT_SECONDS) do |http|
        http.request(http_request)
      end
      raise Error, "Form.io responded with HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
      raise Error, "Form.io request failed: #{e.class}"
    end

    def parse(url)
      URI(url.to_s.strip)
    rescue URI::InvalidURIError
      nil
    end
  end
end
