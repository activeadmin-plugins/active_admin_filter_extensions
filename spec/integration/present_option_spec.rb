# frozen_string_literal: true

require "rails_helper"
require "rack/utils"

# `present:` is the None option's opposite: a select filter's option for the records whose
# attribute holds anything at all. It submits a marker of its own, and only the search is
# handed the `_not_null` condition it stands for.
RSpec.describe "the Present option", type: :feature do
  let(:none) { ActiveAdminFilterExtensions.none_value }
  let(:present) { ActiveAdminFilterExtensions.present_value }
  let(:aa_v4) { ActiveAdminFilterExtensions.aa_v4? }
  let!(:acme) { Account.create!(name: "Acme") }
  let!(:zenith) { Account.create!(name: "Zenith") }

  before do
    Post.create!(title: "acme post", status: "published", position: 20, account: acme)
    Post.create!(title: "zenith post", status: "draft", position: 1, account: zenith)
    Post.create!(title: "orphan post")
  end

  def query_of(url)
    Rack::Utils.parse_nested_query(URI.parse(url).query.to_s)
  end

  def options_of(name)
    page.all("select[name='#{name}'] option").map { |option| [option.text, option.value] }
  end

  def option_of(name, value)
    page.find("select[name='#{name}'] option[value='#{value}']")
  end

  # The entry of one search key in the Current Filters panel, which both moved and changed its
  # hook in Active Admin 4.
  def current_filter(key)
    if aa_v4
      "#active_search_sidebar_section li[data-filter='#{key}']"
    else
      "#search_status_sidebar_section li.current_filter_#{key}"
    end
  end

  it "is listed with the marker it submits" do
    expect(ActiveAdminFilterExtensions.markers).to eq(none: "__none__", present: "__present__")
  end

  it "renders right after the None option" do
    visit "/admin/present_posts"

    expect(options_of("q[account_id_eq]"))
      .to eq([["Any", ""], ["No account", none], ["Present", present],
              ["Acme", acme.id.to_s], ["Zenith", zenith.id.to_s]])
    expect(options_of("q[status_in][]"))
      .to eq([["None", none], ["Any status", present], %w[draft draft], %w[published published]])
  end

  it "renders right after the blank option on a filter with no None" do
    visit "/admin/present_posts"

    expect(options_of("q[position_eq]")).to eq([["Any", ""], ["Present", present], %w[1 1], %w[20 20]])
  end

  describe "the option's hooks for the application's CSS" do
    before { visit "/admin/present_posts" }

    it "carries the gem's classes and names its kind" do
      option = option_of("q[account_id_eq]", present)

      expect(option[:class]).to eq("filter-extensions-option filter-extensions-present")
      expect(option["data-filter-extensions-option"]).to eq("present")
      expect(option_of("q[status_in][]", none)[:class]).to eq("filter-extensions-option filter-extensions-none")
      expect(option_of("q[status_in][]", none)["data-filter-extensions-option"]).to eq("none")
    end

    it "appends the classes of the Hash form" do
      expect(option_of("q[account_id_eq]", none)[:class])
        .to eq("filter-extensions-option filter-extensions-none text-red-700 italic")
      expect(option_of("q[position_eq]", present)[:class])
        .to eq("filter-extensions-option filter-extensions-present font-bold")
    end

    it "leaves the collection's own options bare" do
      option = option_of("q[account_id_eq]", acme.id)

      expect(option[:class]).to be_blank
      expect(option["data-filter-extensions-option"]).to be_nil
    end
  end

  it "lists only the records with the attribute filled in" do
    visit "/admin/present_posts"
    select "Present", from: "q[account_id_eq]"
    click_button "Filter"

    expect(page).to have_content("acme post")
    expect(page).to have_content("zenith post")
    expect(page).to have_no_content("orphan post")
  end

  it "stays selected after the submit, under the key the select submitted" do
    visit "/admin/present_posts"
    select "Present", from: "q[account_id_eq]"
    click_button "Filter"

    expect(query_of(page.current_url)["q"]).to include("account_id_eq" => present)
    expect(page).to have_select("q[account_id_eq]", selected: "Present")
  end

  it "searches Present alone on a multiple select" do
    visit "/admin/present_posts?q%5Bstatus_in%5D%5B%5D=#{present}"

    expect(page).to have_content("acme post")
    expect(page).to have_content("zenith post")
    expect(page).to have_no_content("orphan post")
    expect(page).to have_select("q[status_in][]", selected: ["Any status"])
  end

  it "takes in the values chosen beside it on a multiple select" do
    # Every draft has a status, so "any status, or draft" is "any status".
    visit "/admin/present_posts"
    select "Any status", from: "q[status_in][]"
    select "draft", from: "q[status_in][]"
    click_button "Filter"

    expect(page).to have_content("acme post")
    expect(page).to have_content("zenith post")
    expect(page).to have_no_content("orphan post")
    expect(page).to have_select("q[status_in][]", selected: ["Any status", "draft"])
  end

  it "asks nothing of the attribute beside None" do
    # Empty or not is every record, so the two together search no condition at all.
    visit "/admin/present_posts?q%5Bstatus_in%5D%5B%5D=#{none}&q%5Bstatus_in%5D%5B%5D=#{present}"

    expect(page).to have_content("acme post")
    expect(page).to have_content("zenith post")
    expect(page).to have_content("orphan post")
    expect(page).to have_select("q[status_in][]", selected: ["None", "Any status"])
    expect(page).to have_no_css(current_filter("status_null"))
    expect(page).to have_no_css(current_filter("status_not_null"))
  end

  it "filters the formats the redirect never touches" do
    visit "/admin/present_posts.csv?q%5Baccount_id_eq%5D=#{present}"

    expect(page).to have_content("acme post")
    expect(page).to have_no_content("orphan post")
  end

  it "is a plain value on a filter that declares only None" do
    # Rewritten only where the filter declared it: here it is searched as an account id.
    visit "/admin/none_posts?q%5Baccount_id_eq%5D=#{present}"

    expect(page).to have_no_content("acme post")
    expect(page).to have_no_content("orphan post")
  end

  it "raises for a filter that is neither a select nor a predicate dropdown" do
    expect { visit "/admin/banana_present_posts" }
      .to raise_error(ArgumentError, /:status declares present:.*needs a select that submits _eq or _in/m)
  end

  it "raises for a Hash form key it does not know" do
    expect { visit "/admin/banana_marker_hash_posts" }
      .to raise_error(ArgumentError, /:account: none: takes true, a label or \{ label:, class: \}, got :text/)
  end

  it "answers a required: filter" do
    visit "/admin/required_none_posts?q%5Btitle_cont%5D=post&q%5Baccount_id_eq%5D=#{present}"

    expect(query_of(page.current_url)["q"]).to eq("title_cont" => "post", "account_id_eq" => present)
    expect(page).to have_content("acme post")
    expect(page).to have_no_content("orphan post")
  end

  describe "beside value policies" do
    it "is not handed to validate:" do
      visit "/admin/policed_none_posts?q%5Baccount_id_eq%5D=#{present}"

      expect(page).to have_no_content("Account filter has an invalid value.")
      expect(page).to have_content("acme post")
      expect(page).to have_no_content("orphan post")
    end

    it "is not handed to sanitize:, while the values beside it are" do
      visit "/admin/policed_none_posts?q%5Bposition_in%5D%5B%5D=#{present}&q%5Bposition_in%5D%5B%5D=2x0"

      expect(query_of(page.current_url)["q"]).to eq("position_in" => [present, "20"])
      expect(page).to have_content("acme post")
      expect(page).to have_content("zenith post")
      expect(page).to have_no_content("orphan post")
    end
  end

  describe "in the Current Filters panel" do
    it "reads as the option, not as the condition it became" do
      # Left to Active Admin the `_not_null` condition reads "Account is not null 1".
      visit "/admin/present_posts?q%5Baccount_id_eq%5D=#{present}"

      expect(page).to have_css(current_filter("account_id_not_null"), text: /Account equals\s*Present/)
    end

    it "reads as the option alone when values were chosen beside it" do
      visit "/admin/present_posts?q%5Bstatus_in%5D%5B%5D=#{present}&q%5Bstatus_in%5D%5B%5D=draft"

      expect(page).to have_css(current_filter("status_not_null"), text: /Status equals\s*Any status\z/)
    end
  end
end
