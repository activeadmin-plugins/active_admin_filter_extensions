# frozen_string_literal: true

require "rails_helper"
require "rack/utils"

# On a :string or :numeric filter that picks its predicate from a dropdown, `none:` and
# `present:` are two more predicates in it. They are Ransack's own - `_blank` and `_present` for
# a string, `_null` and `_not_null` for a number - and have nothing to type, so the gem's script
# fills and hides the box Active Admin would not submit empty.
RSpec.describe "the None and Present predicates", type: :feature do
  let(:aa_v4) { ActiveAdminFilterExtensions.aa_v4? }

  before do
    Post.create!(title: "titled", body: "titled body", position: 5)
    Post.create!(title: "", body: "empty title body")
    Post.create!(title: nil, body: "missing title body")
  end

  def query_of(url)
    Rack::Utils.parse_nested_query(URI.parse(url).query.to_s)
  end

  def predicates_of(attribute)
    page.find("#q_#{attribute}_input select")
  end

  def box_of(attribute)
    page.find("#q_#{attribute}_input input", visible: :all)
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

  describe "in the dropdown" do
    before { visit "/admin/predicate_posts" }

    it "close the list of a :string filter, as _blank and _present" do
      options = predicates_of(:title).all("option").map { |option| [option.text, option.value] }

      expect(options.first).to eq(%w[Contains title_cont])
      expect(options.last(2)).to eq([%w[None title_blank], ["Any title", "title_present"]])
    end

    it "close the list of a :numeric filter, as _null and _not_null" do
      options = predicates_of(:position).all("option").map { |option| [option.text, option.value] }

      expect(options.first).to eq(%w[Equals position_eq])
      expect(options.last(2)).to eq([["No position", "position_null"], %w[Present position_not_null]])
    end

    it "carry the hooks the select options carry" do
      none = predicates_of(:title).find("option[value='title_blank']")
      present = predicates_of(:title).find("option[value='title_present']")

      expect(none[:class]).to eq("filter-extensions-option filter-extensions-none")
      expect(none["data-filter-extensions-option"]).to eq("none")
      expect(present[:class]).to eq("filter-extensions-option filter-extensions-present font-bold")
      expect(present["data-filter-extensions-option"]).to eq("present")
      expect(predicates_of(:title).find("option[value='title_cont']")[:class]).to be_blank
    end
  end

  describe "in the search" do
    it "lists the records with no title, an empty one included" do
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=1"

      expect(page).to have_content("empty title body")
      expect(page).to have_content("missing title body")
      expect(page).to have_no_content("titled body")
    end

    it "lists the records with a title" do
      visit "/admin/predicate_posts?q%5Btitle_present%5D=1"

      expect(page).to have_content("titled body")
      expect(page).to have_no_content("empty title body")
      expect(page).to have_no_content("missing title body")
    end

    it "lists the records with no number, and the ones with one" do
      visit "/admin/predicate_posts?q%5Bposition_null%5D=1"

      expect(page).to have_content("empty title body")
      expect(page).to have_no_content("titled body")

      visit "/admin/predicate_posts?q%5Bposition_not_null%5D=1"

      expect(page).to have_content("titled body")
      expect(page).to have_no_content("empty title body")
    end
  end

  it "is restored as the chosen predicate, the box holding what was submitted" do
    visit "/admin/predicate_posts?q%5Btitle_blank%5D=1&q%5Bposition_not_null%5D=1"

    expect(predicates_of(:title).value).to eq("title_blank")
    expect(box_of(:title)[:name]).to eq("q[title_blank]")
    expect(box_of(:title).value).to eq("1")
    expect(predicates_of(:position).value).to eq("position_not_null")
    expect(box_of(:position)[:name]).to eq("q[position_not_null]")
    expect(box_of(:position).value).to eq("1")
  end

  describe "in the Current Filters panel" do
    it "reads as the option, not as the predicate" do
      # Left to Active Admin the condition reads "Title is blank true".
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=1&q%5Bposition_not_null%5D=1"

      expect(page).to have_css(current_filter("title_blank"), text: /Title equals\s*None/)
      expect(page).to have_css(current_filter("position_not_null"), text: /Position equals\s*Present/)
    end

    it "reads under the label the filter gave the option" do
      visit "/admin/predicate_posts?q%5Btitle_present%5D=1&q%5Bposition_null%5D=1"

      expect(page).to have_css(current_filter("title_present"), text: /Title equals\s*Any title/)
      expect(page).to have_css(current_filter("position_null"), text: /Position equals\s*No position/)
    end
  end

  describe "beside the filter's other extensions" do
    it "answers required:, and is not handed to validate:" do
      # Unanswered, the filter imposes its default...
      visit "/admin/policed_predicate_posts"

      expect(query_of(page.current_url)["q"]).to eq("title_cont" => "acme")

      # ...and "1" is the predicate's answer, not a title too short to search.
      visit "/admin/policed_predicate_posts?q%5Btitle_blank%5D=1"

      expect(query_of(page.current_url)["q"]).to eq("title_blank" => "1")
      expect(page).to have_no_content("Title filter is too short.")
      expect(page).to have_content("empty title body")
      expect(page).to have_no_content("titled body")
    end
  end

  it "raises for a :string filter named after a predicate" do
    expect { visit "/admin/banana_none_posts" }
      .to raise_error(ArgumentError, /:title_cont declares none:.*picks its predicate from a dropdown/m)
  end

  # Active Admin's own script renames the box after the chosen predicate and leaves every empty
  # field out of the submit. The gem's script is what makes a predicate with nothing to type
  # reach the server.
  describe "with the gem's script", :js do
    def choose_predicate(attribute, text)
      predicates_of(attribute).select(text)
    end

    it "submits None from a :string filter with nothing typed" do
      visit "/admin/predicate_posts"
      choose_predicate(:title, "None")

      expect(page).to have_css("#q_title_input input", visible: :hidden)

      click_button "Filter"

      expect(page).to have_css(current_filter("title_blank"), text: /Title equals\s*None/)
      expect(query_of(page.current_url)["q"]).to eq("title_blank" => "1")
      expect(page).to have_content("empty title body")
      expect(page).to have_content("missing title body")
      expect(page).to have_no_content("titled body")
      expect(predicates_of(:title).value).to eq("title_blank")
      expect(page).to have_css("#q_title_input input", visible: :hidden)
    end

    it "submits Present from a :string filter, over what was typed" do
      visit "/admin/predicate_posts"
      box_of(:title).set("missing")
      choose_predicate(:title, "Any title")
      click_button "Filter"

      expect(page).to have_css(current_filter("title_present"), text: /Title equals\s*Any title/)
      expect(query_of(page.current_url)["q"]).to eq("title_present" => "1")
      expect(page).to have_content("titled body")
      expect(page).to have_no_content("missing title body")
      expect(predicates_of(:title).value).to eq("title_present")
      expect(page).to have_css("#q_title_input input", visible: :hidden)
    end

    it "submits None and Present from a :numeric filter" do
      visit "/admin/predicate_posts"
      choose_predicate(:position, "No position")
      click_button "Filter"

      expect(page).to have_css(current_filter("position_null"), text: /Position equals\s*No position/)
      expect(query_of(page.current_url)["q"]).to eq("position_null" => "1")
      expect(page).to have_content("empty title body")
      expect(page).to have_no_content("titled body")
      expect(page).to have_css("#q_position_input input", visible: :hidden)

      choose_predicate(:position, "Present")
      click_button "Filter"

      expect(page).to have_css(current_filter("position_not_null"), text: /Position equals\s*Present/)
      expect(query_of(page.current_url)["q"]).to eq("position_not_null" => "1")
      expect(page).to have_content("titled body")
      expect(page).to have_no_content("empty title body")
      expect(predicates_of(:position).value).to eq("position_not_null")
      expect(page).to have_css("#q_position_input input", visible: :hidden)
    end

    # A browser that restores the form on Back sets the select and fires no change event.
    it "names the box after a predicate set without a change event" do
      visit "/admin/predicate_posts?q%5Btitle_cont%5D=x"
      page.execute_script(<<~JS)
        var select = document.querySelector("#q_title_input select");
        select.value = "title_blank";
        window.ActiveAdminFilterExtensions.sync(document);
      JS
      click_button "Filter"

      expect(query_of(page.current_url)["q"]).to eq("title_blank" => "1")
    end

    # Active Admin 3 does not restore a false answer, so it is dropped; neither version may
    # turn it into the opposite search.
    it "never turns a false answer into 1" do
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=0"
      click_button "Filter"

      expect(query_of(page.current_url).dig("q", "title_blank")).not_to eq("1")
    end

    it "answers a predicate picked over a false answer with 1" do
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=0"
      choose_predicate(:title, "Any title")
      choose_predicate(:title, "None")
      click_button "Filter"

      expect(query_of(page.current_url)["q"]).to eq("title_blank" => "1")
    end

    it "keeps a restored predicate through the next submit" do
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=1"
      choose_predicate(:position, "Present")
      click_button "Filter"

      expect(page).to have_css(current_filter("position_not_null"))
      expect(query_of(page.current_url)["q"]).to eq("title_blank" => "1", "position_not_null" => "1")
    end

    it "gives the box back, empty, with any other predicate" do
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=1"

      expect(page).to have_css("#q_title_input input", visible: :hidden)

      choose_predicate(:title, "Contains")

      expect(page).to have_css("#q_title_input input[name='q[title_cont]']", visible: :visible)
      expect(box_of(:title).value).to eq("")

      box_of(:title).set("titled")
      click_button "Filter"

      expect(page).to have_css(current_filter("title_cont"))
      expect(query_of(page.current_url)["q"]).to eq("title_cont" => "titled")
      expect(page).to have_content("titled body")
      expect(page).to have_no_content("empty title body")
    end

    it "leaves the box alone between Active Admin's own predicates" do
      visit "/admin/predicate_posts"
      box_of(:title).set("titled")
      choose_predicate(:title, "Equals")

      expect(page).to have_css("#q_title_input input[name='q[title_eq]']", visible: :visible)
      expect(box_of(:title).value).to eq("titled")
    end
  end
end
