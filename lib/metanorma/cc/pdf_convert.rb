require_relative "presentation/base_convert"
require_relative "presentation/init"
require "metanorma-generic"
require "metanorma/output"

module Metanorma
  module Cc
    class PdfConvert < Metanorma::Generic::PdfConvert
      def presentation_xml_converter
        Presentation::XMLConvert.new(language: @lang, script: @script)
      end

      def initialize(options)
        @libdir = File.expand_path("../../isodoc/cc", __dir__)
        super
      end

      include Presentation::BaseConvert
      include Presentation::Init
    end
  end
end


