require "metanorma/presentation"
require "metanorma/generic/init"
require_relative "base_convert"
require_relative "metadata"
require_relative "xref"
require_relative "../i18n"

module Metanorma
  module Cc
    module Presentation
    module Init
      def metadata_init(lang, script, locale, i18n)
        @meta = Metadata.new(lang, script, locale, i18n)
      end

      def xref_init(lang, script, _klass, i18n, options)
        host = XrefHost.new(language: lang, script: script)
        @xrefs = Xref.new(lang, script, host, i18n, options)
      end

      def i18n_init(lang, script, locale, i18nyaml = nil)
        @i18n = I18n.new(lang, script, locale: locale,
                                       i18nyaml: [i18nyaml,
          Metanorma::Cc.configuration.i18nyaml, @i18nyaml])
      end
    end

    # Xref host: the CC converter behaviour without an output-format stack.
    class XrefHost < Metanorma::Generic::XrefHost
      include BaseConvert
      include Init
    end
  end
end
end
