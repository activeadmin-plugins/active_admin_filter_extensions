# frozen_string_literal: true

require "active_support/core_ext/array/wrap"

module ActiveAdminFilterExtensions
  # `extensions: { none: true, present: true }` - a select filter's options for the records
  # whose attribute is empty, and for the ones where it is not. The select submits a marker
  # under its own key and only the search is handed the `_null` or `_not_null` it stands for,
  # so defaults, policies and the redirect read the request as submitted.
  #
  # On a :string or :numeric filter that picks its predicate from a dropdown, the two are
  # predicates added to that dropdown. Those are Ransack's own and are submitted as they are
  # searched - `q[title_blank]=1` - by the gem's script, which fills the box Active Admin would
  # otherwise leave out of the request for being empty.
  module MarkerOptions
    # What a select derives. _not_eq and _not_in end the same way, and an OR beside their
    # `_not_null` is no reading of "none of these".
    KEY = /(?<!_not)_(eq|in)\z/
    # The predicate each option searches.
    PREDICATES = { none: "null", present: "not_null" }.freeze
    # The same in the dropdown of a :string filter, where an empty string is no value either.
    # Not for a number: `_blank` would compare it with ''.
    STRING_PREDICATES = { none: "blank", present: "present" }.freeze
    # Where the search carries what Current Filters should call each option it searched.
    LABELS = :@marker_option_labels
    # On every option of the gem's, for the application to style: the gem ships no CSS.
    OPTION_CLASS = "filter-extensions-option"
    OPTION_DATA = "data-filter-extensions-option"
    # On the options added to a predicate dropdown only: what the gem's script looks for.
    PREDICATE_DATA = "data-filter-extensions-predicate"
    # The input option the dropdown's None and Present items ride under - see PredicateSelect.
    PREDICATE_ITEMS = :filter_extensions_predicate_items

    def self.predicate_key(key, kind)
      "#{key.to_s.sub(KEY, '')}_#{PREDICATES.fetch(kind)}"
    end

    # @param markers [Hash] :none / :present => what that option submits
    # @return [Array<Symbol>] the options picked in `value`
    def self.chosen(value, markers)
      values = Array.wrap(value)
      markers.select { |_kind, marker| values.include?(marker) }.keys
    end

    # @param keys [Array<String>] the search keys whose select carries the options
    # @return [Hash] the search values, every marker under `keys` turned into its condition
    def self.search_params(params, keys, none, present = nil)
      # rewrite merges the String key "g"; a Symbol :g would sit beside it.
      params = params.transform_keys(&:to_s) if params.is_a?(Hash)
      markers = { none: none, present: present }.compact
      rewrite(params, keys.to_h { |key| [key.to_s, markers] })
    end

    # @param markers [Hash] search key => the { none:, present: } markers its filter declares
    def self.rewrite(params, markers)
      groupings = []
      searched = params.each_with_object({}) do |(key, value), result|
        declared = markers[key.to_s] || {}
        chosen = MarkerOptions.chosen(value, declared)
        next result[key] = value if chosen.empty?
        # Empty or not is every record: the two options together ask nothing of the attribute.
        next if chosen.size == 2
        # Every value is a present one, so the values chosen beside Present narrow nothing.
        next result[predicate_key(key, :present)] = "1" if chosen == [:present]

        null_key = predicate_key(key, :none)
        values = (Array.wrap(value) - declared.values).reject { |element| element.blank? && element != false }
        next result[null_key] = "1" if values.empty?

        # "None or Acme" is an OR, and Ransack only says OR inside a grouping.
        groupings << { "m" => "or", key.to_s => values, null_key => "1" }
      end
      return searched if groupings.empty?

      existing = searched["g"]
      existing = existing.values if existing.is_a?(Hash)
      searched.merge("g" => Array(existing) + groupings)
    end

    protected

    # What Ransack is handed in place of #filtering_params.
    def marker_filter_search_params(params)
      return params if marker_filter_keys.empty?

      declared = marker_filter_keys.to_h { |attribute, key| [key, declared_markers(visible_filters[attribute])] }
      MarkerOptions.rewrite(params, declared)
    end

    # The Current Filters panel is built from the search object alone, so the label of every
    # option this request searched rides on it, under the key of the condition it became.
    def label_marker_filters(search)
      labels = marker_filter_keys.each_with_object({}) do |(attribute, key), result|
        options = visible_filters[attribute]
        chosen = MarkerOptions.chosen(marker_filter_request_value(key), declared_markers(options))
        # None and Present together became no condition, and the panel lists conditions.
        next unless chosen.size == 1

        result[MarkerOptions.predicate_key(key, chosen.first)] = marker_option(options, chosen.first)[:label]
      end
      marker_filters[:predicates].each do |attribute, predicates|
        predicates.each do |kind, predicate|
          key = "#{attribute}_#{predicate}"
          # Answered with a false, the predicate searches its opposite and reads as Ransack's.
          next unless ::Ransack::Constants::TRUE_VALUES.include?(marker_filter_request_value(key))

          labels[key] = marker_option(visible_filters[attribute], kind)[:label]
        end
      end
      search.instance_variable_set(LABELS, labels) if labels.any?
    end

    # A filter's options with its None and Present options heading the collection. The
    # collection is asked of an input built on the form's own search and view, so a Proc, a
    # relation and a filter with no collection: resolve the way the form resolves them.
    def marker_filter_form_options(attribute, options, search, template)
      key = marker_filter_keys[attribute.to_sym]
      return marker_predicate_form_options(attribute, options) unless key

      builder = ::ActiveAdmin::Filters::FormBuilder.new(:q, search, template, {})
      collection = build_filter_input(attribute, options, builder).collection
      if collection.is_a?(String)
        raise ArgumentError, "filter :#{attribute} declares #{declared_marker_names(options)} but its collection " \
                             "is rendered HTML - the option needs a collection of values to head"
      end

      markers = declared_markers(options)
      heading = markers.map { |kind, marker| marker_option_item(marker_option(options, kind), kind, marker) }
      # The collection is pairs by now, and member_label:/member_value: would be sent to them.
      options = options.except(:member_label, :member_value).merge(collection: heading + collection.to_a)
      # Ransack is never handed a marker, and the values chosen beside None sit in a grouping,
      # so the search object cannot say what is selected - the request can.
      requested = marker_filter_request_value(key)
      MarkerOptions.chosen(requested, markers).any? ? options.merge(selected: requested) : options
    end

    private

    # A dropdown filter's options with None and Present closing its list of predicates. The
    # items ride beside the list, for PredicateSelect to render in place of Active Admin's.
    def marker_predicate_form_options(attribute, options)
      predicates = marker_filters[:predicates][attribute.to_sym]
      return options unless predicates

      items = predicates.to_h do |kind, predicate|
        key = "#{attribute}_#{predicate}"
        [key, marker_option_item(marker_option(options, kind), kind, key, PREDICATE_DATA => kind.to_s)]
      end
      filters = build_filter_input(attribute, options).filters | predicates.values.map(&:to_sym)
      options.merge(filters: filters, PREDICATE_ITEMS => items)
    end

    # @return [Hash] filter attribute => search key, for the select filters
    def marker_filter_keys
      marker_filters[:selects]
    end

    # Every visible none: or present: filter, by where its options go: under a select's search
    # key, or into a dropdown as predicates. Materialized on every index request, which is also
    # what refuses, loudly, a filter the options cannot work on.
    #
    # @return [Hash] :selects => { attribute => search key },
    #   :predicates => { attribute => { none: / present: => predicate } }
    def marker_filters
      @marker_filters ||= visible_filters.each_with_object({ selects: {}, predicates: {} }) do |(attribute, options), result|
        declared = declared_markers(options).keys
        next if declared.empty?

        validate_marker_options(attribute, options)
        keys = filter_search_keys(attribute, options)
        input = build_filter_input(attribute, options)
        if input.is_a?(::Formtastic::Inputs::SelectInput) && keys.size == 1 && keys.first.match?(KEY)
          result[:selects][attribute.to_sym] = keys.first
        elsif (predicates = dropdown_predicates(input))
          result[:predicates][attribute.to_sym] = predicates.slice(*declared)
        else
          raise ArgumentError, "filter :#{attribute} declares #{declared_marker_names(options)} but its " \
                               "#{input.as} input submits #{keys.join(' and ')} - a None or Present " \
                               "option needs a select that submits _eq or _in, or a :string or " \
                               ":numeric filter that picks its predicate from a dropdown"
        end
      end
    end

    # What the two options search in this input's predicate dropdown, if it renders one: a
    # filter named after a predicate renders the box alone.
    def dropdown_predicates(input)
      predicates =
        case input
        when ::ActiveAdmin::Inputs::Filters::StringInput then STRING_PREDICATES
        when ::ActiveAdmin::Inputs::Filters::NumericInput then PREDICATES
        end
      predicates unless predicates.nil? || input.seems_searchable?
    end

    # @return [Hash] :none / :present => its marker, for the options this filter declares
    def declared_markers(options)
      declared = PREDICATES.keys.select { |kind| options[kind] }
      declared.empty? ? {} : ActiveAdminFilterExtensions.markers.slice(*declared)
    end

    def declared_marker_names(options)
      declared_markers(options).keys.map { |kind| "#{kind}:" }.join(" and ")
    end

    def validate_marker_options(attribute, options)
      declared_markers(options).each_key do |kind|
        next unless options[kind].is_a?(Hash)

        unknown = options[kind].keys.map(&:to_sym) - %i[label class]
        next if unknown.empty?

        raise ArgumentError, "filter :#{attribute}: #{kind}: takes true, a label or { label:, class: }, " \
                             "got #{unknown.map(&:inspect).join(', ')}"
      end
    end

    def marker_filter_request_value(key)
      filtering_params.find { |name, _| name.to_s == key }&.last
    end

    # What the filter declared for one option: `true`, a label, or { label:, class: }.
    #
    # @return [Hash] the option's :label, and its :class with the gem's own in front
    def marker_option(options, kind)
      declared = options[kind]
      declared = declared.is_a?(Hash) ? declared.transform_keys(&:to_sym) : { label: declared }
      label = declared[:label]
      label = I18n.t(kind, scope: :active_admin_filter_extensions, default: kind.to_s.capitalize) if label.nil? || label == true

      { label: label.to_s, class: [OPTION_CLASS, "filter-extensions-#{kind}", *declared[:class]].join(" ") }
    end

    # One item of a select: the html attributes ride third, to options_for_select.
    def marker_option_item(option, kind, value, attributes = {})
      [option[:label], value, { class: option[:class], OPTION_DATA => kind.to_s }.merge(attributes)]
    end
  end

  # The name the None option shipped under, kept for the callers of .search_params and KEY.
  NoneOption = MarkerOptions
end
