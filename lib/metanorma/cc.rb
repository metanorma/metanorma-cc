require "metanorma-core"
require "metanorma-generic"
require_relative "./cc/processor"
require "metanorma/cc/document"

module Metanorma
  module Cc
    class Configuration < Metanorma::Generic::Configuration
      def initialize(*args)
        super
      end
    end

    class << self
      extend Forwardable

      # The flavor configuration lives on the current Ractor's Context, not
      # in a module ivar, so a worker Ractor never reads main-Ractor state.
      def configuration
        configs = Metanorma::Context.current.fetch(:flavor_configurations) { {} }
        configs[self] ||= Configuration.new
      end

      def configuration=(config)
        configs = Metanorma::Context.current.fetch(:flavor_configurations) { {} }
        configs[self] = config
      end

      Configuration::CONFIG_ATTRS.each do |attr_name|
        def_delegator :configuration, attr_name
      end

      def configure
        yield(configuration)
      end
    end

    configure {}
  end
end
Metanorma::Registry.instance.register(Metanorma::Cc::Processor)
