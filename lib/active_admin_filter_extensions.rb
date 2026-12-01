# frozen_string_literal: true

require "activeadmin"
require "active_support/core_ext/object/deep_dup"
require "active_admin_filter_extensions/version"

# The violation messages live in plain i18n - config/locales/en.yml here, overridable by the
# application's own locale files under the same keys.
I18n.load_path += Dir[File.expand_path("../config/locales/*.yml", __dir__)]
require "active_admin_filter_extensions/data_access"
require "active_admin_filter_extensions/filter_options"
require "active_admin_filter_extensions/search_keys"
require "active_admin_filter_extensions/required_filters"
require "active_admin_filter_extensions/filter_defaults"
require "active_admin_filter_extensions/marker_options"
require "active_admin_filter_extensions/filters_form"
require "active_admin_filter_extensions/redirect"
require "active_admin_filter_extensions/policies"
require "active_admin_filter_extensions/notice"
require "active_admin_filter_extensions/engine"

module ActiveAdminFilterExtensions
  class << self
    # Where a filters notice goes when the resource does not say. Active Admin writes action
    # results to :notice, and an app whose layout renders its own key for "why this page is
    # cut down" would otherwise repeat `flash_key:` on every index that declares a notice:
    #
    #   ActiveAdminFilterExtensions.notice_flash_key = :notice_message
    #
    # Read when the notice is written, not when the resource is registered, so initializer
    # order does not decide it.
    attr_writer :notice_flash_key

    def notice_flash_key
      @notice_flash_key ||= :notice
    end

    # What the None option of a select filter submits (`extensions: { none: true }`). Move it
    # where a real value of a filtered column could spell the same thing.
    attr_writer :none_value

    def none_value
      @none_value ||= "__none__"
    end

    # What the Present option submits (`extensions: { present: true }`).
    attr_writer :present_value

    def present_value
      @present_value ||= "__present__"
    end

    # @return [Hash] :none / :present => what that option submits
    def markers
      { none: none_value, present: present_value }
    end

    # Active Admin 4 moved the filters form helper and the Current Filters section.
    def aa_v4?
      return @aa_v4 if defined?(@aa_v4)

      @aa_v4 = Gem::Version.new(ActiveAdmin::VERSION) >= Gem::Version.new("4.0.0.beta1")
    end

    # Active Admin 4's layout renders only the :error, :alert and :notice flash keys.
    def warning_flash_key
      aa_v4? ? :alert : :warning
    end
  end
end

# `add_filter` stores whatever options it is given without a whitelist, so `default:` needs no
# registration of its own.
ActiveAdmin.before_load do |_app|
  # Prepended, because it replaces Active Admin's own #apply_filtering.
  ActiveAdmin::ResourceController.prepend ActiveAdminFilterExtensions::DataAccess
  # Included, because it only adds - and a resource overriding one of its seams in a
  # `controller do` block should win, which is what including gives.
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::FilterOptions
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::SearchKeys
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::RequiredFilters
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::FilterDefaults
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::MarkerOptions
  ActiveAdmin::ResourceController.helper_method :filtering_params, :applied_filter_params,
                                                :filter_default_values, :visible_filters,
                                                :marker_filter_form_options

  ActiveAdmin::ResourceDSL.include ActiveAdminFilterExtensions::Policies::ResourcePolicyDSL
  ActiveAdmin::Resource.include ActiveAdminFilterExtensions::Policies::ResourcePolicySettings
  ActiveAdmin::ResourceDSL.include ActiveAdminFilterExtensions::Notice
  ActiveAdmin::Resource.include ActiveAdminFilterExtensions::NoticeResource
  # Policies before the redirect: a sanitized or reset value must be what the redirect
  # decision - and therefore the URL - is computed from.
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::Policies::Controller
  ActiveAdmin::ResourceController.include ActiveAdminFilterExtensions::Redirect
  ActiveAdmin::Filters::Active.prepend ActiveAdminFilterExtensions::CurrentFilters
  ActiveAdmin::Inputs::Filters::StringInput.prepend ActiveAdminFilterExtensions::PredicateSelect
  ActiveAdmin::Inputs::Filters::NumericInput.prepend ActiveAdminFilterExtensions::PredicateSelect
  if ActiveAdminFilterExtensions.aa_v4?
    ActiveAdmin::Resource.prepend ActiveAdminFilterExtensions::ResourceExtensionV4
    ActiveAdmin::FormHelper.prepend ActiveAdminFilterExtensions::ViewHelper
  else
    ActiveAdmin::Resource.prepend ActiveAdminFilterExtensions::ResourceExtension
    ActiveAdmin::Filters::ViewHelper.prepend ActiveAdminFilterExtensions::ViewHelper
    ActiveAdmin::Filters::ActiveSidebar.prepend ActiveAdminFilterExtensions::ActiveSidebar
  end
end
