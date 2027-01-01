module Metanorma
  module Cc
    class I18n < Metanorma::Generic::I18n
      def configuration
        Metanorma::Cc.configuration
      end
    end
  end
end
