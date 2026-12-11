# frozen_string_literal: true

require "rails_helper"

RSpec.describe Formio::ApiClient do
  subject(:client) { described_class.new(api_key:, project_host: "nucore-live.form.io") }

  let(:api_key) { "secret-api-key" }
  let(:submission_url) { "https://nucore-live.form.io/servicerequest/submission/abc123" }

  describe "#handles?" do
    it "is true for https URLs on the configured project host" do
      expect(client.handles?(submission_url)).to be true
    end

    it "is false for other Form.io projects" do
      expect(client.handles?("https://nucore-staging.form.io/servicerequest/submission/abc123")).to be false
    end

    it "is false for hosts that only end with the project host" do
      expect(client.handles?("https://evil-nucore-live.form.io/servicerequest")).to be false
    end

    it "is false for non-https URLs" do
      expect(client.handles?("http://nucore-live.form.io/servicerequest")).to be false
    end

    context "without an API key" do
      let(:api_key) { nil }

      it "is false" do
        expect(client.handles?(submission_url)).to be false
      end
    end
  end

  describe "#form_url_for" do
    it "removes the submission path" do
      expect(client.form_url_for(submission_url)).to eq("https://nucore-live.form.io/servicerequest")
    end
  end

  describe "#fetch_submission" do
    it "requests the submission with the API key" do
      stub_request(:get, submission_url)
        .with(headers: { "x-token" => api_key })
        .to_return(status: 200, body: { _id: "abc123", data: { name: "Test" } }.to_json)

      expect(client.fetch_submission(submission_url)).to eq("_id" => "abc123", "data" => { "name" => "Test" })
    end

    it "raises an error when Form.io rejects the request" do
      stub_request(:get, submission_url).to_return(status: 401, body: "Unauthorized")

      expect { client.fetch_submission(submission_url) }.to raise_error(described_class::Error, /401/)
    end

    it "raises an error when Form.io times out" do
      stub_request(:get, submission_url).to_timeout

      expect { client.fetch_submission(submission_url) }.to raise_error(described_class::Error)
    end

    it "only requests submission URLs" do
      expect { client.fetch_submission("https://nucore-live.form.io/servicerequest") }
        .to raise_error(described_class::Error)
    end
  end

  describe "#create_submission" do
    let(:form_url) { "https://nucore-live.form.io/servicerequest" }

    it "posts the submission data to the form with the API key" do
      create_request = stub_request(:post, "#{form_url}/submission")
                       .with(headers: { "x-token" => api_key }, body: { data: { name: "New" } }.to_json)
                       .to_return(status: 201, body: { _id: "abc123", data: { name: "New" } }.to_json)

      expect(client.create_submission(form_url, { name: "New" })).to eq("_id" => "abc123", "data" => { "name" => "New" })
      expect(create_request).to have_been_made.once
    end

    it "only posts to forms of the configured project" do
      expect { client.create_submission("https://other.form.io/servicerequest", {}) }.to raise_error(described_class::Error)
      expect { client.create_submission(submission_url, {}) }.to raise_error(described_class::Error)
    end
  end

  describe "#submission_url_for" do
    let(:form_url) { "https://nucore-live.form.io/servicerequest" }

    it "builds the submission url from the Form.io response" do
      expect(client.submission_url_for(form_url, { "_id" => "abc123" })).to eq(submission_url)
    end

    it "raises an error without a valid submission id" do
      expect { client.submission_url_for(form_url, { "_id" => "../other" }) }.to raise_error(described_class::Error)
    end
  end

  describe "#update_submission" do
    it "puts the submission data with the API key" do
      update_request = stub_request(:put, submission_url)
                       .with(headers: { "x-token" => api_key }, body: { data: { name: "Updated" } }.to_json)
                       .to_return(status: 200, body: { _id: "abc123", data: { name: "Updated" } }.to_json)

      expect(client.update_submission(submission_url, { name: "Updated" })).to eq("_id" => "abc123", "data" => { "name" => "Updated" })
      expect(update_request).to have_been_made.once
    end
  end
end
