require "metanorma/processor"
require "metanorma/docx"

module Metanorma
  module Cc
    class Processor < Metanorma::Generic::Processor
      def configuration
        Metanorma::Cc.configuration
      end

      def initialize
        # Single name per flavor: the legacy `csd` short was retired with
        # the DEFAULT_ALIASES table in metanorma-core.
        @short = %i[cc]
        @input_format = :asciidoc
        @asciidoctor_backend = :cc
      end

      def output_formats
        super.merge(
          html: "html",
          pdf: "pdf",
          doc: "doc",
          docx: "docx",
        )
      end

      # Metanorma::Docx reads presentation XML: without this the compile
      # hands :docx the semantic XML, which has no fmt-* renderings.
      def use_presentation_xml(ext)
        return true if ext == :docx

        super
      end

      def version
        "Metanorma::Cc #{Metanorma::Cc::VERSION}"
      end

      def output(isodoc_node, inname, outname, format, options = {})
        options_preprocess(options)
        case format
        when :html
          fonts = { body: options[:bodyfont], header: options[:headerfont],
                    monospace: options[:monospacefont] }.compact
          Metanorma::Core::Isodoc.create(
            :cc, presxml: false, html_engine: :document,
                  lang: options[:language] || "en",
                  script: options[:script] || "Latn",
                  fonts: fonts.empty? ? nil : fonts
          ).convert(inname, isodoc_node, nil, outname)
        when :doc
          IsoDoc::Cc::WordConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :docx
          # Shared core DOCX converter; :doc stays on the legacy WordConvert.
          Metanorma::Docx.convert(isodoc_node || inname, outname)
        when :pdf
          IsoDoc::Cc::PdfConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :presentation
          IsoDoc::Cc::PresentationXMLConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end
    end
  end
end
