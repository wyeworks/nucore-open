# frozen_string_literal: true

require "rails_helper"
require "controller_spec_helper"

RSpec.describe PriceGroupProductsController do
  render_views

  before(:all) { create_users }

  before(:each) do
    @authable = FactoryBot.create(:setup_facility)
    @product = FactoryBot.create(:instrument, facility: @authable)
    create_price_group_products
    @params = { facility_id: @authable.url_name, id: @product.url_name }
  end

  context "edit" do
    before :each do
      @method = :get
      @action = :edit
    end

    # Edit is really a view/show, so all operators can view, but
    # only the managers can submit
    it_should_allow_operators_only do
      assert_init_price_group_products
      is_expected.to render_template "edit"
    end
  end

  context "update" do
    before :each do
      @method = :put
      @action = :update

      PriceGroup.all.each do |pg|
        @params.merge!(pg_key(pg) => { reservation_window: 5, purchase: "1" })
      end
    end

    it_should_allow_managers_only :redirect, "to update existing PriceGroupProducts" do
      assert_init_price_group_products
      expect(PriceGroupProduct.count).to eq(PriceGroup.count)
      @price_group_products.each { |pgp| expect(pgp.reload.reservation_window).to eq(5) }
      assert_successful_update
    end

    it "should remove PriceGroupProduct when a PriceGroup cannot purchase" do
      pg = PriceGroup.first
      @params[pg_key(pg)] = nil
      expect(PriceGroupProduct.count).to eq(PriceGroup.count)
      maybe_grant_always_sign_in :director
      do_request
      expect(PriceGroupProduct.count).to eq(PriceGroup.count - 1)
      assert_successful_update
    end

    it "should create PriceGroupProducts when a PriceGroup can purchase" do
      pgp = @price_group_products.first
      pgp.destroy
      expect(PriceGroupProduct.count).to eq(PriceGroup.count - 1)
      maybe_grant_always_sign_in :director
      do_request
      expect(PriceGroupProduct.count).to eq(PriceGroup.count)
      assert_successful_update
    end

    it "should error if no reservation window given on instrument" do
      pg = PriceGroup.first
      @params[pg_key(pg)][:reservation_window] = ""
      maybe_grant_always_sign_in :director
      do_request
      expect(flash[:notice]).to be_nil
      expect(flash[:error]).not_to be_nil
      assert_update_redirect
    end

    context "with a reservation window only price group and the feature off", feature_setting: { "pricing.reservation_window_only_price_groups" => false } do
      let!(:window_only_group) { create(:price_group, :reservation_window_only, facility: @authable) }

      before { maybe_grant_always_sign_in :director }

      it "lists the group with the pricing groups" do
        get :edit, params: @params.slice(:facility_id, :id)

        expect(assigns(:price_group_products).map(&:price_group)).to include(window_only_group)
        expect(assigns(:window_only_price_group_products)).to be_empty
      end
    end

    context "with a reservation window only price group and the feature on", feature_setting: { "pricing.reservation_window_only_price_groups" => true } do
      let!(:window_only_group) { create(:price_group, :reservation_window_only, facility: @authable) }

      before { maybe_grant_always_sign_in :director }

      it "sets the window even though the group has no price policies" do
        @params[pg_key(window_only_group)] = { reservation_window: 90 }
        do_request

        pgp = PriceGroupProduct.find_by(price_group: window_only_group, product: @product)
        expect(pgp.reservation_window).to eq(90)
        assert_successful_update
      end

      ["abc", "-5", "0", "3.5"].each do |invalid_window|
        it "does not save #{invalid_window.inspect} as the window" do
          PriceGroupProduct.create!(price_group: window_only_group, product: @product, reservation_window: 90)
          @params[pg_key(window_only_group)] = { reservation_window: invalid_window }
          do_request

          expect(PriceGroupProduct.find_by(price_group: window_only_group, product: @product).reservation_window).to eq(90)
          expect(flash[:error]).to include("must be a whole number of days greater than 0")
          expect(flash[:notice]).to be_nil
          assert_update_redirect
        end
      end

      it "removes the window when it is left blank" do
        PriceGroupProduct.create!(price_group: window_only_group, product: @product, reservation_window: 90)
        @params[pg_key(window_only_group)] = { reservation_window: "" }
        do_request

        expect(PriceGroupProduct.find_by(price_group: window_only_group, product: @product)).to be_nil
        assert_successful_update
      end

      it "lists the group separately from the pricing groups" do
        get :edit, params: @params.slice(:facility_id, :id)

        expect(assigns(:window_only_price_group_products).map(&:price_group)).to eq([window_only_group])
        expect(assigns(:price_group_products).map(&:price_group)).not_to include(window_only_group)
        expect(response.body).to include("Reservation Window Only Groups")
      end

      it "ignores the group on non-instruments" do
        @product = create(:item, facility: @authable)
        create_price_group_products
        PriceGroupProduct.where(price_group: window_only_group, product: @product).destroy_all
        @params[:id] = @product.url_name
        @params[pg_key(window_only_group)] = { reservation_window: 90 }
        do_request

        expect(PriceGroupProduct.find_by(price_group: window_only_group, product: @product)).to be_nil
        assert_successful_update
      end
    end

    it "should not error if no reservation window given on non-instrument" do
      @product = FactoryBot.create(:item, facility: @authable)
      create_price_group_products
      pg = @price_group_products.first.price_group
      @params[pg_key(pg)][:reservation_window] = ""
      @params[:id] = @product.url_name
      maybe_grant_always_sign_in :director
      do_request
      assert_successful_update
    end
  end

  private

  def pg_key(price_group)
    :"price_group_#{price_group.id}"
  end

  def create_price_group_products
    @price_group_products = []

    PriceGroup.all.each do |pg|
      price_group_product = PriceGroupProduct.find_or_create_by(price_group_id: pg.id, product_id: @product.id)

      if @product.is_a? Instrument
        price_group_product.reservation_window = 14
        assert price_group_product.save
      end

      @price_group_products << price_group_product
    end
  end

  def assert_update_redirect
    assert_redirected_to edit_facility_price_group_product_path(@authable, @product)
  end

  def assert_successful_update
    expect(flash[:notice]).not_to be_nil
    expect(flash[:error]).to be_nil
    assert_update_redirect
  end

  def assert_init_price_group_products
    expect(assigns[:product]).to eq(@product)
    expect(assigns[:is_instrument]).to eq(@product.is_a?(Instrument))
    PriceGroup.all.each { |pg| expect(assigns[:price_groups]).to be_include pg }
    @price_group_products.each { |pgp| expect(assigns[:price_group_products]).to be_include pgp }
    expect(assigns[:price_group_products]).to be_include assigns[:price_group_product]
  end
end
