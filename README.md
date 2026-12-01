# active_admin_filter_extensions

Declarative extensions for Active Admin index filters: defaults, mandatory windows, value
policies and honest URLs - one `extensions:` option on the filter instead of a hand-rolled
`before_action` mutating `params[:q]`.

```ruby
filter :created_at, as: :date_time_range,
       extensions: { required: { unless: %i[id_eq uuid_eq] },  # the window every request gets...
                     default:   -> { 1.day.ago.beginning_of_day.. },  # ...and what it defaults to
                     max_range: 90.days }                      # wider is refused, loudly
```

**What ships:**

* [`default:`](#usage) - the filter's default value: scalar, Range, Hash of predicates, or a
  per-request Proc; applied to a bare visit, absent from one the admin filtered themselves.
* [`required:`](#required-filters-the-mandatory-window) - the mandatory window: the default
  applies whenever the filter's keys are absent, whatever else the request carries;
  `{ if:/unless: key(s) }` names the searches that switch it on or off.
* [`with:`](#filters-that-only-make-sense-together) - all-or-none groups (year with month):
  half an answer resets to the defaults with a warning.
* [`sanitize:` / `validate:`](#value-policies-sanitize-and-validate) - strip what typing drags
  in, refuse what the search cannot mean; built-ins `:digits`, `:integer`, `:ip`.
* [`on_invalid:`](#on_invalid-what-a-violated-policy-does) - what a violation does: `:reset`
  (drop + refill the default), `:reject` (bounce back), `:empty` (render nothing, keep the input).
* [`max_range:` / `min:`](#window-policies-max_range-and-min) - range caps and retention
  floors on two-ended filters.
* [`message:`](#value-policies-sanitize-and-validate) and plain-i18n defaults for every
  violation text.
* [`none:` / `present:`](#none-and-present-options) - None and Present options on a select
  filter, and None and Present predicates on a string or numeric one, for the records whose
  attribute is empty and the ones where it is not.
* [`default_filters_notice`](#telling-the-admin-why) - the flash that tells the admin why the
  page shows a slice; [`require_any_filter`](#resource-level-guard) - an index that waits to
  be asked.
* [The redirect](#the-redirect) - a bare HTML visit answers with one 302 to itself with the
  effective filters spelled out, so a copied URL shows the same page to whoever opens it.

Some index pages are not "a list you may want to narrow down", they are "a list that is only
meaningful, or only affordable, inside a window": a log table partitioned by date, a page backed
by an external service that will not answer an unbounded query, a queue an agent should land on.
Active Admin has no way to say so, so every app of this size grows a `before_action` that mutates
`params[:q]`. This is that, as options on the filter itself.

```ruby
ActiveAdmin.register Order do
  filter :state_eq, as: :select, collection: %w[pending paid], extensions: { default: "pending" }
end
```

## Install

```ruby
gem "active_admin_filter_extensions", "~> 1.0"
```

The gem is published on RubyGems.

## The extensions: container

Everything this gem adds lives under one filter option, so its names can never collide with
Formtastic's. A gem key left flat raises rather than quietly meaning something else:

```ruby
filter :title_cont, as: :string, extensions: { default: "acme" }   # right
filter :title_cont, as: :string, default: "acme"                  # raises
```

With one carve-out: `required:` and `min:` are Formtastic input options in their own right, so
flat they belong to the form and pass through untouched. This gem answers to them only inside
`extensions:`.

```ruby
filter :position, as: :number, min: 0                          # Formtastic's - renders min="0"
filter :created_at, as: :date_range, extensions: { min: -> { 2.months.ago } }  # the gem's floor
```

## Usage

A default is a **value**. Which Ransack key it lands under is the input's business, and the
input is asked - so a `:select` gets `_eq`, a `:check_boxes` gets `_in` under the association's
primary key, and a `:string` gets whichever predicate heads its dropdown, including when the
resource or the namespace has reordered that list:

```ruby
filter :status,     as: :select,      extensions: { default: "active" }
filter :author,     as: :check_boxes, extensions: { default: [1, 2] }
filter :created_at, as: :date_range,  extensions: { default: -> { 1.week.ago..Time.current } }
filter :created_at, as: :date_range,  extensions: { default: -> { 1.week.ago.. } }  # lower bound only
filter :title,                        extensions: { default: "acme" }
```

**A Range** fills a two-ended input, one bound per end; leave an end off and that end is left to
the admin. Handing a single value to a two-ended input raises, rather than picking an end for you.
So does an exclusive range (`a...b`): the input submits `gteq` and `lteq`, so the excluded end has
no spelling there and would be searched after all.

Anything relative to now belongs in a Proc, as above. `filter` runs when the resource file is
loaded, so `default: 1.week.ago..` would pin the window to the moment the process booted and let
it drift for as long as that process lives - quietly, and worst on the long-running ones. A Proc
is re-read on every request.

**A Proc** is evaluated against the controller on every request, and a `nil` result applies no
filter, which is how a default is made conditional or read off the signed-in admin:

```ruby
filter :author_id_eq, extensions: { default: -> { current_admin_user.id unless current_admin_user.admin? } }
filter :queue_eq,     extensions: { default: -> { current_admin_user.default_queue } }
```

Asking the input means you get whatever that input actually submits, which is not always the
predicate the docs of some other app would lead you to expect. A `:string` filter submits the
head of its dropdown, and an app that re-registers Ransack's aliases - `contains`, `equals`,
`starts_with` - reorders that list, so `default: "acme"` may search for equality rather than a
substring. That is correct, since it is what an untouched form submits there, but check it
rather than assume.

Deriving needs a resource Ransack can search. A resource backed by something else - an
ActiveResource model standing in for an HTTP API, say - has no `ransack`, and the derivation
raises rather than guessing:

    filter :created_at declares a `default:` but could not work out which search key it submits
    (NoMethodError: undefined method 'ransack' ...) - name the predicate with a Hash instead

**A Hash** names the predicates outright, for that case and for when the input's own predicate
is not the one you want:

```ruby
filter :title, extensions: { default: { eq: "acme" } }     # rather than the _cont it would submit
filter :created_at, as: :date_range, extensions: { default: { gteq: -> { 1.week.ago } } }
```

A filter hidden by `:if` or `:unless` imposes no default either — it would filter the collection
with no control on screen to undo it.

## Getting out of a default

Defaults apply only while the request carries no filters of its own.

* The default also seeds the visible form, so the admin can see why the list is filtered and edit
  that value like any other filter.
* **Blank the field and press Filter** to see the unfiltered collection. Active Admin disables
  empty fields on submit, so a blank submission sends no `q` at all and is told apart from a first
  visit by `commit`.
* **Clear Filters** drops `commit` along with `q`, so it returns the page to its defaults rather
  than to an empty filter set.

## Widening when the defaults apply

By default they apply to a request that carries no filters of its own. A resource that always
carries something in `q` — a customer id pinned by a nested route, say — can widen that:

```ruby
controller do
  def filter_defaults_apply?
    super || params[:q].keys == %w[customer_id_eq]
  end
end
```

Whatever the request asked for wins over a default, so the pinned value survives.

## Telling the admin why

An index that quietly shows a slice of the table owes the admin a word about it:

```ruby
ActiveAdmin.register Export do
  default_filters_notice "Records for the last month are displayed by default"
  filter :created_at, as: :date_range, extensions: { default: { gteq: -> { 1.month.ago } } }
end
```

The message is flashed only when the defaults actually took effect. Pass `flash_key:` to use
something other than `:notice`, or move the default for the whole application once:

```ruby
# config/initializers/active_admin_filter_extensions.rb
ActiveAdminFilterExtensions.notice_flash_key = :filters_notice
```

Worth doing where the layout renders its own key for "why this page is cut down": Active Admin
writes action results to `:notice`, and on a shared key the arriving message wins, so a batch
action's result would silence the notice. The key is read when the notice is written and
`flash_key:` on the resource still beats it.

On Active Admin 4 the stock layout renders only the `:error`, `:alert` and `:notice` flash
keys, so a key of your own needs an override of `app/views/active_admin/_flash_messages.html.erb`
that renders it. The `with:` and `require_any_filter` warnings go to `:alert` there, and to
`:warning` on Active Admin 3. An `:alert` that arrived with the request wins over the warning.
[activeadmin/activeadmin#9161](https://github.com/activeadmin/activeadmin/pull/9161) makes the
layout render every key; until a release ships it, the override is still needed.

## Required filters: the mandatory window

Some tables must never be queried without a bound - a log partitioned by date, a CDR table
where an unbounded scan is an outage. `required: true` promotes the filter's default from
"applies to a bare request" to "applies whenever THIS filter's keys are absent", whatever
else the request carries - and a blank filters-form submission gets the window back rather
than the whole table:

```ruby
filter :time_start, as: :date_time_range,
       extensions: { required: { unless: %i[id_eq uuid_eq] },  # a search naming one record escapes it
                 default:  -> { 1.day.ago.beginning_of_day..Date.tomorrow.end_of_day } }
```

`required: true` is unconditional. A Hash narrows it: `{ unless: keys }` excuses the window
beside those keys, `{ if: keys }` imposes it only beside those keys; both take a Symbol or an
Array and combine.

The required window is group-wide: a request that touched ANY of the filter's own keys has
answered it - an upper bound alone is honored as given, never completed from the default
into a pair the admin did not mean. What a half-open range may not mean is `max_range:`'s
business. `required:` without a `default:` raises on the first index request: mandatory with nothing
to fall back on is a configuration error, not a quiet empty page. The defaults notice
speaks whenever a default actually reached the search - including onto a partly-filtered
request.

## What the policies do and do not guard

A value policy watches every request key that names its filter's attribute - the derived
head key and the sibling predicates a dropdown submits (`position_gt` beside a policed
`position_eq`). The deliberate boundaries:

* **Window, required and with: groups watch their derived and named keys** - not arbitrary
  predicates of other attributes. Policies are guard rails for the UI the filter renders -
  for hostile-proof filtering, whitelist at the model
  (`ransackable_attributes`/`ransackable_scopes`), which is also where Ransack itself draws
  the trust line.
* **A policed key refuses non-string shapes.** `?q[title_cont][value]=x` executes
  byte-identically to the scalar, so a Hash- or Array-wrapped value on a policed key is
  treated as a violation, not ignored.
* **A `required:` filter whose Proc default resolves to nil imposes nothing for that
  request.** That is how a per-admin default opts out ("no COMMERCIAL narrowing for this
  admin"); for a window that must never be absent, return a window from every branch of the
  Proc.
* **`sanitize:` must be idempotent** - sanitizing its own output must change nothing. In the
  redirect the sanitized value comes back in the URL for another pass; a sanitizer
  that keeps rewriting is an infinite redirect, and the gem raises on the first request
  instead of looping.

## Filters that only make sense together

```ruby
filter :month, as: :select, collection: 1..12,
       extensions: { default: -> { Date.current.month }, with: :year_eq }
```

A filter declared `with:` its partner key(s) - a Symbol or an Array - forms one group out of
its own search keys and the partners: either every key of the group is answered or none. A
half-answered group is reset to the declared defaults with a warning, whichever side the half
came from. Declare it on either member; mirrored declarations dedupe to the one group they
both name.

## Resource-level guard

```ruby
require_any_filter notice: "You must specify at least one filter"
```

`require_any_filter` makes an index answer no question until it is asked one: a bare visit -
a blank form submission included - renders an empty collection with the notice, never the
whole table. Resource-level on purpose: "any filter at all" belongs to no single filter. A
scope tab counts as a question: Active Admin puts a count on it, and answering it with an empty
page would contradict the tab.

## on_invalid: what a violated policy does

Three named consequences, because the inventoried apps genuinely used them:

```ruby
filter :time_start, ..., extensions: { max_range: 90.days }         # :reset is the default
filter :customer_id, extensions: { validate: ->(v) { :invalid unless v.match?(/\A\d+\z/) }, on_invalid: :reject }
filter :name_eq, extensions: { validate: ->(v) { ... }, on_invalid: :empty }
```

* `:reset` - drop the offending key(s), `flash[:error]`, the declared `default:` refills.
* `:reject` - `flash[:error]` and bounce back the way the request came (bare index when
  there is no referer). Off the HTML path - a CSV or JSON index - it degrades to `:reset`:
  there is nowhere to bounce to and no flash to read.
* `:empty` - render an empty collection with the message, keeping the admin's input in the
  form: "nothing found because the value is malformed" stops masquerading as an honestly
  empty result.

The URL always ends up telling the truth: the redirect compares the
search that will actually run against the query string as the browser sent it, so a value a
policy rewrote (sanitize) or dropped redirects once to the corrected address.

## Window policies: max_range and min

The range caps and retention floors, declared where the window is:

```ruby
filter :time_start, as: :date_time_range,
       extensions: { required:  true,
                 default:   -> { 1.day.ago.beginning_of_day..Date.tomorrow.end_of_day },
                 max_range: 90.days,
                 min:       -> { 2.months.ago } }
```

A violation - unparseable bound, inverted range, wider than `max_range:`, earlier than
`min:` - resets the PAIR: both bounds dropped, one `flash[:error]`, the declared default
refills. An open upper bound is measured against now; a FUTURE lower bound with no upper
bound selects a not-yet-written window and passes. A default that would itself violate the
policy raises on first use - resetting into a refused window is a loop, not a fallback.
Messages are i18n keys under `active_admin_filter_extensions.*` (`range_invalid`,
`range_too_wide` with `%{limit}` (the cap in the units it was declared in, "90 days" or
"6 hours"), `before_floor` with `%{floor}`), shipped with English
defaults.

## Value policies: sanitize and validate

The guards every app of this size hand-rolls in index before_actions - strip what typing
drags in, refuse what the search cannot mean - as options on the filter itself:

```ruby
filter :ip_contains, as: :string,
       extensions: { sanitize: ->(value) { value.sub(%r{/+\z}, "") },
                 validate: :ip }                  # built-in; or a callable

filter :title_cont, as: :string,
       extensions: { default:  "acme",
                 validate: ->(value) { "Title must not contain digits." if value.match?(/\d/) } }

filter :id_eq, as: :string,
       extensions: { sanitize: :digits,               # built-in: strip to digits
                 validate: :integer }             # built-in: must fit a PG int4
```

`sanitize:` rewrites the value in place before anything reads it - including the redirect
decision, so the URL carries what was actually searched.
`validate:` answers nil for a good value, or a message: a String used verbatim, or a Symbol
looked up under the `active_admin_filter_extensions.*` i18n scope with `%{filter}` available.

On a violation the policy is `:reset`: the offending key is dropped from `q`, the message
lands in `flash[:error]` (and rides the redirect), and the filter's declared `default:` - if
any - refills through the ordinary merge. The defaults notice stays quiet on that render:
the error already explains why the page shows the default slice.

## None and Present options

A select filter cannot ask for the records whose attribute is empty, or for the ones where it
holds anything at all: no value of its collection means either. `none:` and `present:` add the
options, first in the list after the blank one, None before Present:

```ruby
filter :account, as: :select, collection: proc { Account.order(:name) },
       extensions: { none: true, present: true }
filter :status, as: :select, multiple: true, collection: %w[draft published],
       extensions: { none: "No status" } # the option's label
```

`true` labels the option from the i18n keys `active_admin_filter_extensions.none` ("None") and
`active_admin_filter_extensions.present` ("Present"); a String is the label itself. None
searches `_null` on the filter's attribute, Present searches `_not_null`. On a multiple select:

* None beside other values searches "any of these, or empty".
* Present beside other values searches Present alone: every value is a present one.
* None and Present together search every record, so no condition is applied.

The select submits a marker under its own key - `q[account_id_eq]=__none__` or
`q[account_id_eq]=__present__` - and only the search is handed the condition. The URL, the form
and the other extensions read the request as submitted: `required:` counts either option as an
answer, `sanitize:` and `validate:` are not handed the marker, and
`default: -> { ActiveAdminFilterExtensions.none_value }` opens the index on the empty records.
The Current Filters panel shows the label: "Account equals None", "Account equals Present".
Move a marker where a real value could spell the same thing:

```ruby
ActiveAdminFilterExtensions.none_value = "__empty__"
ActiveAdminFilterExtensions.present_value = "__filled__"
```

### On a string or numeric filter

A `:string` or `:numeric` filter that picks its predicate from a dropdown takes the same two
options, as two more predicates closing the list:

```ruby
filter :title, extensions: { none: true, present: true }
filter :position, as: :numeric, extensions: { none: "No position" }
```

A string filter searches `_blank` and `_present`, so an empty string counts as none; a numeric
one searches `_null` and `_not_null`. These are Ransack's own predicates and the URL says them
as they are searched: `q[title_blank]=1`. `required:` counts them as an answer, `sanitize:` and
`validate:` are not handed the `1`, and the Current Filters panel reads "Title equals None".
A default such as `default: { blank: "1" }` is not handed to them either.

So the same string column splits differently on a select and in the dropdown. Ransack does not
trim, so a value of only spaces counts as present:

| `title` | Select None (`_null`) | Select Present (`_not_null`) | Dropdown None (`_blank`) | Dropdown Present (`_present`) |
| --- | --- | --- | --- | --- |
| `"john"` | | yes | | yes |
| `""` | | yes | yes | |
| `" "` | | yes | | yes |
| `NULL` | yes | | yes | |

Such a predicate has nothing to type, and Active Admin leaves an empty box out of the submit.
The gem's script fills the box and hides it. Without the script the two predicates filter
nothing, so load it on every page with a filters form.

Active Admin 3 (Sprockets), in `app/assets/javascripts/active_admin.js`:

```javascript
//= require active_admin_filter_extensions
```

Active Admin 4 (import map): the gem pins the module `active_admin_filter_extensions` into
`ActiveAdmin.importmap`. If your Active Admin has the `javascript_modules` setting, the gem adds
itself to it and pages import it automatically. Otherwise override
`app/views/active_admin/_html_head.html.erb` (copy it from Active Admin) and add after the
`javascript_importmap_tags` line:

```erb
<%= javascript_import_module_tag "active_admin_filter_extensions" %>
```

If you use active_admin_theme 4, add the module to its list in an initializer instead:

```ruby
ActiveAdminTheme.javascripts += %w[active_admin_filter_extensions]
```

The script listens on `document`, so it does not depend on the order it is loaded in. For a
filters form the page inserts on its own, call `ActiveAdminFilterExtensions.sync(form)`.

Any other filter raises on `none:` or `present:`: check boxes, a date range, a select that
submits `_not_eq` or `_not_in`, a string filter named after its predicate (`filter :title_cont`).

### Styling the options

The gem ships no CSS. Every option it adds, to a select or to a predicate dropdown, carries
classes and a data attribute to style:

```html
<option class="filter-extensions-option filter-extensions-none" data-filter-extensions-option="none" value="__none__">None</option>
<option class="filter-extensions-option filter-extensions-present" data-filter-extensions-option="present" value="__present__">Present</option>
```

A Hash gives the option classes of its own beside the label, appended to the gem's:

```ruby
filter :account, as: :select,
       extensions: { none: { label: "No account", class: "text-red-700 italic" },
                     present: { class: "font-bold" } }
```

```css
.filter-extensions-none { font-style: italic; }
[data-filter-extensions-option] { color: #b91c1c; }
```

A browser styles an `<option>` only so far. A Tom Select widget - the active_admin_theme
searchable select - copies the option's classes onto the option it renders in the dropdown and
onto the selected item, so the same selectors style both.

### Dependent selects

A dependent select - the active_admin_theme searchable select with `depends_on:`, say - sends
its parent's value to its options endpoint, so that endpoint is sent the marker too. It is
applied there when the endpoint is an Active Admin index that declares the same filter with
`none:` or `present:`. An endpoint that searches `q` on its own is handed the marker as a plain
value, and can have it rewritten:

```ruby
markers = ActiveAdminFilterExtensions.markers # { none: "__none__", present: "__present__" }
q = ActiveAdminFilterExtensions::MarkerOptions.search_params(q, %w[account_id_eq], markers[:none], markers[:present])
```

## The redirect

A bare visit to the index redirects once to itself with the effective filters spelled out in
the query string. A relative default is frozen to the dates it came to, a per-admin default
to the values this admin saw - so the address the admin copies shows the same page to whoever
opens it, instead of re-resolving the defaults against the recipient's clock and account. A
declared `default_filters_notice` rides the redirect. The price: +1 redirect on every bare
visit, and a bookmarked URL pins the defaults of the day it was made rather than following
the code. Non-HTML requests (CSV, JSON) are never redirected; the defaults filter them all
the same.

Four prints in small type:

* **Code that rewrites `q` in a `before_action`** (sanitizers that delete invalid ranges,
  say) runs after the redirect has already compared the request against the defaults - the
  URL then keeps saying what the sanitizer removed. Rewrite `q` before the gem sees it, or
  declare the rule as a `sanitize:`/`validate:` extension and let the redirect carry the
  corrected value.
* **The redirect runs after authentication but before Active Admin's index authorization**,
  so an authenticated admin without read rights on a resource still receives the 302 whose
  Location spells out that resource's defaults. Keep per-role secrets out of defaults.
* **Ransack's structural keys are stripped on resources that declare something of this
  gem's.** `q[m]`, `q[g]` and `q[c]` turn a required, capped window into `window OR anything`
  and nest conditions no value policy ever sees, so where a policy guards the filters they
  are a bypass rather than an answer. A resource that declares no extension keeps them - the
  hand-built `q[g]` OR link is the standard Active Admin workaround. Sorting (`q[s]`) is
  never a condition and is never touched.
* **Anything that reads `params[:q]` for the effective filters** (drill-down links, exports)
  should read `filtering_params` instead - on the rendered page they agree, but only
  `filtering_params` is also right on the non-redirected formats. A page that translates those
  values before passing them on - renaming a key an input suffixed, turning a sentinel into
  another predicate - wants `applied_filter_params`: the same values as an indifferent copy,
  safe to read by symbol and to mutate. Both are helpers, so a view can call them too.

## Active Admin 4

The gem works on Active Admin 3.5 and 4 from the same release. It ships no CSS, and one
script, which only the [None and Present predicates](#on-a-string-or-numeric-filter) need.
On Active Admin 4 the filters section keeps Active Admin's own `h3.filters-form-title`, and
the Current Filters section (`#active_search_sidebar_section`) also shows when only defaults
apply. Page objects can select the filters form by `[data-filter-extensions-form]` and, on
Active Admin 4, its title by `[data-filter-extensions-title]`.

Tested against Active Admin 3.5 and 4.0.0.beta23 on Rails 8.0 and 8.1, under Ruby 3.3, 3.4
and 4.0.

The suite runs on Active Admin 3.5 by default. The `AA` and `RAILS` variables pick other
versions; `Gemfile.lock` is not committed, so re-resolve the bundle when switching:

```sh
AA=4.0.0.beta23 bundle update activeadmin
AA=4.0.0.beta23 bundle exec rake spec
```

## License

MIT
