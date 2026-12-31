require "metanorma/processor"
require "metanorma/docx"

module Metanorma
  module Cc
    class Processor < Metanorma::Generic::Processor
      # :doc and :docx name the same file, and the compile runs output
      # formats in parallel: one DOCX write at a time.
      DOCX_LOCK = Thread::Mutex.new

      # Page header and footer of DOCX, worded as in the Word template;
      # the %{...} are filled by Metanorma::Docx from bibdata. The CC
      # identifier already ends in the year.
      DOCX_HEADER = "The Calendaring and Scheduling Consortium, Inc. " \
                    "%{identifier}".freeze
      DOCX_COPYRIGHT = "© The Calendaring and Scheduling Consortium, Inc." \
                       "%[ %{year}] – All rights reserved".freeze
      DOCX_PAGE = {
        header: "\t#{DOCX_HEADER}",
        footer: "#{DOCX_COPYRIGHT}\t%{page}",
        even_header: DOCX_HEADER,
        even_footer: "%{page}\t#{DOCX_COPYRIGHT}",
        cover_header: DOCX_COPYRIGHT,
      }.freeze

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
          # :doc is another name for :docx, and writes a .docx file.
          doc: "docx",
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
        when :doc, :docx
          write_docx(isodoc_node || inname, outname)
        when :pdf
          Metanorma::Cc::PdfConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :presentation
          Metanorma::Cc::Presentation::XMLConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end

      private

      # The shared core DOCX converter. A .doc name is never given DOCX
      # content.
      def write_docx(presentation_xml, outname)
        DOCX_LOCK.synchronize do
          Metanorma::Docx.convert(presentation_xml,
                                  outname.sub(/\.doc\z/i, ".docx"),
                                  **DOCX_PAGE)
        end
      end
    end
  end
end
