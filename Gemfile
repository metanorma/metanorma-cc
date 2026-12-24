Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

# Metanorma::Docx is not in a metanorma release yet (metanorma/metanorma#1930)
gem "metanorma", github: "metanorma/metanorma", branch: "main"
gem "metanorma-plugin-lutaml", github: "metanorma/metanorma-plugin-lutaml", branch: "main"
gem "kaleidl", "~> 0.1"

group :development, :test do
  gem "rubocop-rake"
  gem "rubocop-rspec"
  gem "sassc-embedded", "~> 1"
end

eval_gemfile("Gemfile.devel") rescue nil
