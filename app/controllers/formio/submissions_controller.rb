# frozen_string_literal: true

module Formio
  class SubmissionsController < ApplicationController
    layout "formio"

    before_action :load_authenticated_submission, only: [:show, :edit]
    before_action :authorize_authenticated_submission, only: :update
    before_action :authorize_authenticated_form, only: :create

    def show
      @formio_url = params[:formio_url]
    end

    def new
      @formio_url = params[:formio_url]
      @prefill_data = prefill_data
      @redirect_url = redirect_url
      @create_url = formio_submission_path(receiver_id: order_detail.id) if authenticated_submission?
    end

    def edit
      @formio_url = params[:formio_url]
      @redirect_url = redirect_url
    end

    def create
      submission = formio_api_client.create_submission(survey_form_url, submission_data)
      receiver = ExternalServiceReceiver.find_or_initialize_by(receiver_id: order_detail.id, external_service_id: survey.id)
      receiver.receiver = order_detail
      survey_url = formio_api_client.submission_url_for(survey_form_url, submission)
      receiver.response_data = { show_url: survey_url, edit_url: survey_url }.to_json
      receiver.save!
      render json: submission, status: :created
    rescue ApiClient::Error => e
      Rails.logger.error("Could not create Form.io submission for order detail #{order_detail.id}: #{e.message}")
      render json: { error: t("formio.submissions.save_error") }, status: :bad_gateway
    end

    def update
      submission = formio_api_client.update_submission(submission_url, submission_data)
      render json: submission
    rescue ApiClient::Error => e
      Rails.logger.error("Could not update Form.io submission for order detail #{order_detail.id}: #{e.message}")
      render json: { error: t("formio.submissions.save_error") }, status: :bad_gateway
    end

    private

    # NUcore’s SurveysController expects a referer param, which contains the page
    # to which NUcore should redirect after it processes a form submission. However,
    # the success_url that we get from UrlService does not include this param. Instead,
    # we get it as a separate param, so we construct the full redirect_url here to
    # avoid changing code for unrelated integrations
    def redirect_url
      referer_url = URI(params[:referer])
      URI(params[:success_url]).tap do |success_url|
        success_url_params = Rack::Utils.parse_query(success_url.query)
        success_url.query = success_url_params.merge(referer: referer_url.to_s).to_query
      end.to_s
    end

    def order_detail
      @order_detail ||= OrderDetail.find(params[:receiver_id])
    end

    def ability_resource
      action_name == "create" || authenticated_submission? ? order_detail : super
    end

    def formio_api_client
      @formio_api_client ||= ApiClient.new
    end

    def authenticated_submission?
      formio_api_client.handles?(params[:formio_url])
    end

    def load_authenticated_submission
      return unless authenticated_submission?

      authorize! action_name == "edit" ? :update : :show, order_detail
      @form_url = formio_api_client.form_url_for(submission_url)
      @submission = formio_api_client.fetch_submission(submission_url)
    rescue ApiClient::Error => e
      Rails.logger.error("Could not load Form.io submission for order detail #{order_detail.id}: #{e.message}")
      render plain: t("formio.submissions.load_error"), status: :bad_gateway
    end

    def authorize_authenticated_submission
      raise ActiveRecord::RecordNotFound unless authenticated_submission?

      authorize! :update, order_detail
    end

    def authorize_authenticated_form
      raise ActiveRecord::RecordNotFound unless survey && formio_api_client.form_url?(survey_form_url)

      authorize! :update, order_detail
    end

    def survey
      @survey ||= order_detail.product.try(:active_survey)
    end

    def survey_form_url
      survey.location.to_s.strip
    end

    def submission_url
      url = params[:formio_url].to_s.strip
      stored_urls = order_detail.external_service_receiver&.submission_urls || []
      raise ActiveRecord::RecordNotFound unless formio_api_client.submission_url?(url) && stored_urls.include?(url)

      url
    end

    def submission_data
      params.require(:submission).require(:data).permit!.to_h
    end

    def prefill_data
      {
        accountOwnerEmail: order_detail.account.owner_user.email,
        accountOwnerName: order_detail.account.owner_user.full_name,
        accountOwnerUsername: order_detail.account.owner_user.username,
        nucoreOrderNumber: order_detail.order_number,
        orderedAtDate: order_detail.created_at.to_s,
        orderedForEmail: order_detail.user.email,
        orderedForName: order_detail.user.full_name,
        orderedForUsernname: order_detail.user.username,
        paymentSourceAccountNumber: order_detail.account.account_number,
      }.merge(extra_prefill_data)
    end

    # Hook for university-specific forks to override this method and provide extra
    # data that doesn’t come from nucore-open
    def extra_prefill_data
      {}
    end
  end
end
