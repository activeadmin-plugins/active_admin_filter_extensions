# frozen_string_literal: true

module ActiveAdminFilterExtensions
  JAVASCRIPT_MODULE = "active_admin_filter_extensions"

  # Serves the gem's one script, app/assets/javascripts/active_admin_filter_extensions.js. An
  # engine's app/assets is on the asset paths, which is all Sprockets needs on Active Admin 3
  # and all Propshaft needs on Active Admin 4.
  class Engine < ::Rails::Engine
    # Active Admin 4 renders an import map of its own, so the module is pinned there.
    initializer "active_admin_filter_extensions.importmap", after: "active_admin.importmap" do |app|
      next unless ActiveAdminFilterExtensions.aa_v4? && app.config.respond_to?(:importmap)

      ActiveAdmin.importmap.draw(root.join("config", "importmap.rb"))
    end

    # The import map resolves every pin, and Sprockets raises for a file outside the precompile
    # list. Propshaft has no such list.
    initializer "active_admin_filter_extensions.precompile", group: :all do |app|
      next unless ActiveAdminFilterExtensions.aa_v4? && app.config.respond_to?(:assets)

      precompile = app.config.assets.precompile
      precompile << "#{JAVASCRIPT_MODULE}.js" if precompile.is_a?(Array)
    end

    # javascript_modules is pending upstream (activeadmin/activeadmin#9148).
    config.after_initialize do
      if ActiveAdmin.application.respond_to?(:javascript_modules)
        ActiveAdmin.application.javascript_modules |= [JAVASCRIPT_MODULE]
      end
    end
  end
end
