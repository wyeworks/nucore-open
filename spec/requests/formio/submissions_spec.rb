# frozen_string_literal: true

require "rails_helper"

RSpec.describe "formio::submissions", type: :request do
  let(:product) { create(:setup_service) }
  let(:order) { create(:setup_order, product:) }
  let(:order_detail) { order.order_details.last }
  let(:user) { create(:user) }
  let(:params) do
    {
      receiver_id: order_detail.id,
      formio_url: "https://form.io/some/formio/url",
      success_url: "https://nucore.test/some/success/url",
      referer: "https://nucore.test/",
    }
  end

  let(:formio_api_key) { nil }
  let(:formio_project_host) { nil }

  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("FORMIO_API_KEY", nil).and_return(formio_api_key)
    allow(ENV).to receive(:fetch).with("FORMIO_PROJECT_HOST", nil).and_return(formio_project_host)
    login_as user
  end

  describe "#new" do
    it "renders the form correctly" do
      get(new_formio_submission_path, params:)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "#show" do
    it "renders the form correctly" do
      get(formio_submission_path, params:)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "#edit" do
    it "renders the form correctly" do
      get(edit_formio_submission_path, params:)

      expect(response).to have_http_status(:ok)
    end
  end

  context "with a Form.io API key for the submission's project" do
    let(:formio_api_key) { "secret-api-key" }
    let(:formio_project_host) { "nucore-live.form.io" }
    let(:form_url) { "https://#{formio_project_host}/servicerequest" }
    let(:submission_url) { "#{form_url}/submission/abc123" }
    let(:submission) { { "_id" => "abc123", "data" => { "sampleName" => "Sample </script> 1" } } }
    let(:params) do
      {
        receiver_id: order_detail.id,
        formio_url: submission_url,
        success_url: "https://nucore.test/some/success/url",
        referer: "https://nucore.test/",
      }
    end

    let(:external_service) { create(:external_service, location: form_url) }

    before do
      ExternalServicePasser.create!(passer: product, external_service:, active: true)
      ExternalServiceReceiver.create!(
        receiver: order_detail,
        external_service:,
        response_data: { show_url: submission_url, edit_url: submission_url }.to_json,
      )

      stub_request(:get, submission_url)
        .with(headers: { "x-token" => "secret-api-key" })
        .to_return(status: 200, body: submission.to_json, headers: { "Content-Type" => "application/json" })
    end

    describe "#new" do
      let(:user) { order.user }

      it "saves the new submission through NUcore" do
        get(new_formio_submission_path, params: params.merge(formio_url: form_url))

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("handleFormioServerSubmission")
        expect(response.body).to include(formio_submission_path(receiver_id: order_detail.id).to_json)
      end
    end

    describe "#create" do
      let(:create_params) { { submission: { data: { sampleName: "New" } } } }
      let!(:create_request) do
        stub_request(:post, "#{form_url}/submission")
          .with(headers: { "x-token" => "secret-api-key" }, body: { data: { sampleName: "New" } }.to_json)
          .to_return(status: 201, body: { "_id" => "def456", "data" => { "sampleName" => "New" } }.to_json)
      end

      def create_submission
        post(
          formio_submission_path(receiver_id: order_detail.id),
          params: create_params.to_json,
          headers: { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" },
        )
      end

      context "as the user who placed the order" do
        let(:user) { order.user }

        it "creates the submission in Form.io and links it to the order detail" do
          create_submission

          expect(response).to have_http_status(:created)
          expect(create_request).to have_been_made.once
          expect(order_detail.reload.external_service_receiver.submission_urls).to eq ["#{form_url}/submission/def456"]
        end

        context "when Form.io returns an error" do
          before { stub_request(:post, "#{form_url}/submission").to_return(status: 500) }

          it "does not link a new submission" do
            create_submission

            expect(response).to have_http_status(:bad_gateway)
            expect(response.parsed_body).to eq("error" => I18n.t("formio.submissions.save_error"))
            expect(order_detail.reload.external_service_receiver.submission_urls).to eq [submission_url]
          end
        end
      end

      context "as an unrelated user" do
        it "does not create the submission" do
          create_submission

          expect(response).to have_http_status(:forbidden)
          expect(create_request).not_to have_been_made
        end
      end
    end

    describe "#show" do
      context "as the user who placed the order" do
        let(:user) { order.user }

        it "renders the submission loaded with the API key" do
          get(formio_submission_path, params:)

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("sampleName")
          expect(response.body).to include(form_url.to_json)
          expect(response.body).not_to include("Sample </script> 1")
          expect(response.body).not_to include("secret-api-key")
        end
      end

      context "as facility staff" do
        let(:user) { create(:user, :staff, facility: product.facility) }

        it "renders the submission" do
          get(formio_submission_path, params:)

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("sampleName")
        end
      end

      context "as an unrelated user" do
        it "does not load the submission" do
          get(formio_submission_path, params:)

          expect(response).to have_http_status(:forbidden)
          expect(a_request(:get, submission_url)).not_to have_been_made
        end
      end

      context "when the URL does not belong to the order detail" do
        let(:user) { order.user }

        it "does not load the submission" do
          get(formio_submission_path, params: params.merge(formio_url: "#{form_url}/submission/other456"))

          expect(response).to have_http_status(:not_found)
          expect(a_request(:get, /other456/)).not_to have_been_made
        end
      end

      context "when Form.io returns an error" do
        let(:user) { order.user }

        before { stub_request(:get, submission_url).to_return(status: 401) }

        it "renders an error message" do
          get(formio_submission_path, params:)

          expect(response).to have_http_status(:bad_gateway)
          expect(response.body).to eq(I18n.t("formio.submissions.load_error"))
        end
      end
    end

    describe "#edit" do
      context "as the user who placed the order" do
        let(:user) { order.user }

        it "renders the submission with the NUcore update url" do
          get(edit_formio_submission_path, params:)

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("sampleName")
          expect(response.body).to include("handleFormioServerSubmission")
        end
      end

      context "as an unrelated user" do
        it "is forbidden" do
          get(edit_formio_submission_path, params:)

          expect(response).to have_http_status(:forbidden)
        end
      end
    end

    describe "#update" do
      let(:update_params) { { submission: { data: { sampleName: "Updated" } } } }
      let!(:update_request) do
        stub_request(:put, submission_url)
          .with(headers: { "x-token" => "secret-api-key" }, body: { data: { sampleName: "Updated" } }.to_json)
          .to_return(status: 200, body: { "_id" => "abc123", "data" => { "sampleName" => "Updated" } }.to_json)
      end

      def update_submission
        put(
          formio_submission_path(formio_url: submission_url, receiver_id: order_detail.id),
          params: update_params.to_json,
          headers: { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" },
        )
      end

      context "as the user who placed the order" do
        let(:user) { order.user }

        it "updates the submission in Form.io with the API key" do
          update_submission

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body).to eq("_id" => "abc123", "data" => { "sampleName" => "Updated" })
          expect(update_request).to have_been_made.once
        end

        context "when Form.io returns an error" do
          before { stub_request(:put, submission_url).to_return(status: 500) }

          it "returns an error" do
            update_submission

            expect(response).to have_http_status(:bad_gateway)
            expect(response.parsed_body).to eq("error" => I18n.t("formio.submissions.save_error"))
          end
        end
      end

      context "as an unrelated user" do
        it "does not update the submission" do
          update_submission

          expect(response).to have_http_status(:forbidden)
          expect(update_request).not_to have_been_made
        end
      end
    end
  end

  context "without a Form.io API key" do
    let(:user) { order.user }
    let(:params) do
      {
        receiver_id: order_detail.id,
        formio_url: "https://nucore-live.form.io/servicerequest/submission/abc123",
        success_url: "https://nucore.test/some/success/url",
        referer: "https://nucore.test/",
      }
    end

    it "renders the form loaded directly from Form.io" do
      get(formio_submission_path, params:)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("https://nucore-live.form.io/servicerequest/submission/abc123")
    end

    it "does not allow creating submissions through NUcore" do
      post(formio_submission_path(receiver_id: order_detail.id), params: { submission: { data: { a: 1 } } })

      expect(response).to have_http_status(:not_found)
    end

    it "does not allow updates through NUcore" do
      put(formio_submission_path(formio_url: params[:formio_url], receiver_id: order_detail.id), params: { submission: { data: { a: 1 } } })

      expect(response).to have_http_status(:not_found)
    end
  end
end
