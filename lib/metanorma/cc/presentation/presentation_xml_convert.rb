require_relative "init"
require "metanorma-generic"
require "metanorma/presentation"

module Metanorma
  module Cc
    module Presentation
    class XMLConvert < Metanorma::Generic::PresentationXMLConvert

      def presentation_xml_converter
        self.class.new(language: @lang, script: @script)
      end
      def annex_delim(_elem)
        "<br/>"
      end

      def ul_label_list(_elem)
        %w(&#x2014;)
      end

      include Init
    end
  end
end
end
