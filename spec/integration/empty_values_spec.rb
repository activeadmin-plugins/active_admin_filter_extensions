# frozen_string_literal: true

require "rails_helper"

# Which of "john", "", " " and NULL each None and Present returns on a string column. A select
# searches _null and _not_null, the predicate dropdown _blank and _present. The README's table
# says the same.
RSpec.describe "None and Present over empty strings", type: :feature do
  before do
    { "john" => "john body", "" => "empty body", " " => "space body", nil => "null body" }
      .each { |title, body| Post.create!(title: title, body: body) }
  end

  def expect_bodies(*shown)
    all = ["john body", "empty body", "space body", "null body"]
    shown.each { |body| expect(page).to have_content(body) }
    (all - shown).each { |body| expect(page).to have_no_content(body) }
  end

  describe "on a select" do
    it "finds only NULL with None" do
      visit "/admin/select_title_posts?q%5Btitle_eq%5D=__none__"

      expect_bodies("null body")
    end

    it "finds every other row with Present" do
      visit "/admin/select_title_posts?q%5Btitle_eq%5D=__present__"

      expect_bodies("john body", "empty body", "space body")
    end
  end

  describe "in the predicate dropdown" do
    it "finds NULL and the empty string with None" do
      visit "/admin/predicate_posts?q%5Btitle_blank%5D=1"

      expect_bodies("empty body", "null body")
    end

    it "finds a name and the spaces with Present" do
      visit "/admin/predicate_posts?q%5Btitle_present%5D=1"

      expect_bodies("john body", "space body")
    end
  end

  it "imposes a None predicate default without judging it by validate: or sanitize:" do
    visit "/admin/default_predicate_posts"

    expect(Rack::Utils.parse_nested_query(URI.parse(page.current_url).query.to_s)["q"])
      .to eq("title_blank" => "1")
    expect(page).to have_no_content("Title filter is too short.")
    expect_bodies("empty body", "null body")
  end
end
