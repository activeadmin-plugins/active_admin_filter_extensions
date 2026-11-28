# frozen_string_literal: true

require "spec_helper"

# What a caller outside the controller is given: the rewrite of a `q` that carries the markers.
# A select's options endpoint searches the parent filter's value this way.
RSpec.describe ActiveAdminFilterExtensions::MarkerOptions do
  let(:none) { "__none__" }
  let(:present) { "__present__" }

  it "answers to the name the None option shipped under" do
    expect(ActiveAdminFilterExtensions::NoneOption).to equal(described_class)
    expect("account_id_eq").to match(ActiveAdminFilterExtensions::NoneOption::KEY)
    expect("account_id_not_eq").to_not match(ActiveAdminFilterExtensions::NoneOption::KEY)
  end

  describe ".search_params" do
    it "turns the None marker into _null, under the given keys only" do
      params = { "account_id_eq" => none, "status_eq" => none, "title_cont" => "post" }

      expect(described_class.search_params(params, %w[account_id_eq], none))
        .to eq("account_id_null" => "1", "status_eq" => none, "title_cont" => "post")
    end

    it "groups None with the values chosen beside it" do
      expect(described_class.search_params({ "status_in" => [none, "draft"] }, %w[status_in], none))
        .to eq("g" => [{ "m" => "or", "status_in" => %w[draft], "status_null" => "1" }])
    end

    it "leaves the Present marker alone unless it is given" do
      expect(described_class.search_params({ "account_id_eq" => present }, %w[account_id_eq], none))
        .to eq("account_id_eq" => present)
    end

    it "turns the Present marker into _not_null, dropping the values beside it" do
      params = { "account_id_eq" => present, "status_in" => [present, "draft"] }

      expect(described_class.search_params(params, %w[account_id_eq status_in], none, present))
        .to eq("account_id_not_null" => "1", "status_not_null" => "1")
    end

    it "searches no condition for None and Present together" do
      params = { "status_in" => [none, present, "draft"], "title_cont" => "post" }

      expect(described_class.search_params(params, %w[status_in], none, present)).to eq("title_cont" => "post")
    end
  end
end
