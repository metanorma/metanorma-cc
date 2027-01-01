# frozen_string_literal: true

require "date"
require "liquid"
require "relaton/bib"
require "metanorma/document"
require "metanorma/document/relaton"

module Metanorma
  module Cc
    module Document
      class Builder
        # The CC bibliographic record: the generic flavor's bibdata built
        # from the document attributes and the CC configuration (the
        # CalConnect publisher identity, the docid_template identifier, the
        # committee subdivision and the CC extension), as the legacy
        # generic front end builds it.
        class Bibdata
          B = ::Relaton::Bib

          DATETYPES = %w[
            published accessed created implemented obsoleted confirmed updated
            corrected issued circulated unchanged received vote-started
            vote-ended announced
          ].freeze

          def self.build(node, converter: nil)
            new(node, converter).build
          end

          def initialize(node, converter)
            @node = node
            @converter = converter
          end

          def build
            bib_ext = ext
            bib_ext.schema_version = nil
            item = ::Relaton::Bib::ItemData.new(
              type: "standard",
              title: titles,
              docidentifier: identifiers,
              docnumber: blank(attr("docnumber")),
              contributor: contributors,
              language: [language],
              script: [script],
              status: status,
              copyright: copyright,
              date: dates,
              source: sources,
              edition: edition,
              version: version,
              keyword: keywords,
              ext: bib_ext,
            )
            item.schema_version = nil
            item
          end

          private

          def attr(name)
            @node&.attr(name)
          end

          def blank(value)
            value.nil? || value.to_s.empty? ? nil : value.to_s
          end

          def config
            Metanorma::Cc.configuration
          end

          def language
            blank(attr("language")) || "en"
          end

          def script
            blank(attr("script")) ||
              Metanorma::Utils.default_script(language)
          end

          def smartformat(text)
            Metanorma::Utils.smartformat(text.to_s)
          end

          # ---- titles --------------------------------------------------------

          def titles
            list = []
            title = blank(attr("title"))
            if title && blank(attr("title-en")).nil?
              list << title_model(title, "en", "main")
            end
            @node.attributes.each do |key, value|
              match = /\Atitle-(?<rest>.+)\z/.match(key.to_s) or next
              type, lang = match[:rest].split("-", 2)
              if lang.nil?
                lang = type
                type = "main"
              end
              next if value.nil? || value.to_s.empty?

              list << title_model(value, lang, type)
            end
            if list.empty?
              fallback = blank(attr("doctitle"))
              list << title_model(fallback, language, "main") if fallback
            end
            list
          end

          def title_model(text, lang, type)
            B::Title.new(type: type, content: smartformat(text),
                         language: lang)
          end

          # ---- identifiers ---------------------------------------------------

          def identifiers
            content = blank(attr("docidentifier")) || docid_template_value
            return [] if content.nil?

            [B::Docidentifier.new(content: content, primary: true,
                                  type: identifier_type)]
          end

          def identifier_type
            blank(attr("publisher_abbr")) || blank(attr("publisher")) ||
              config.organization_name_short.to_s
          end

          def docid_template_value
            template = blank(config.docid_template)
            return nil if template.nil?

            vars = {
              "doctype_abbr" => doctype_abbreviation,
              "stageabbr" => stage_abbreviation,
              "docnumeric" => attr("docnumber"),
              "docyear" => docyear,
              "agency" => config.organization_name_short,
            }
            Liquid::Template.parse(template).render(vars).strip
          end

          def docyear
            blank(attr("copyright-year")) || Date.today.year.to_s
          end

          def doctype_value
            blank(attr("doctype")) || blank(config.default_doctype) ||
              "standard"
          end

          def doctype_abbreviation
            blank(attr("doctype-abbrev")) ||
              (config.doctypes && config.doctypes[doctype_value])
          end

          def stage_value
            blank(attr("status")) || blank(attr("docstage")) ||
              blank(config.default_stage) || "published"
          end

          def stage_abbreviation
            abbreviations = config.stage_abbreviations
            return nil unless abbreviations

            Hash(abbreviations)[stage_value]
          end

          # ---- contributors --------------------------------------------------

          def contributors
            list = [org_contributor("author", default_publisher)]
            list.concat(committee_contributors)
            list << org_contributor("publisher", default_publisher)
            list.concat(sponsor_contributors)
            list
          end

          def default_publisher
            config.organization_name_long.to_s
          end

          def organization_model(name, subdivisions: [])
            B::Organization.new(
              name: [B::TypedLocalizedString.new(content: name.to_s)],
              subdivision: subdivisions,
            )
          end

          def org_contributor(role, name, description: nil)
            B::Contributor.new(
              role: [B::Contributor::Role.new(
                type: role,
                description: description ? [B::LocalizedMarkedUpString.new(
                  content: description,
                )] : [],
              )],
              organization: organization_model(name),
            )
          end

          def sponsor_contributors
            [%w(sponsor enabler), %w(authorizer authorizer)].flat_map do |key, role|
              value = blank(attr(key)) or next []
              value.split(/,\s*/).map { |name| org_contributor(role, name) }
            end
          end

          def committee_contributors
            types = Array(config.committee_types || "committee")
            type = types.first.to_s
            name = blank(attr(type))
            return [] if name.nil? && blank(attr("#{type}-number")).nil?

            subdivision = B::Subdivision.new(
              type: type.sub(/\Aapproval-/, "").tr("-", " ").capitalize,
              name: name ? [B::TypedLocalizedString.new(content: name)] : [],
            )
            [B::Contributor.new(
              role: [B::Contributor::Role.new(
                type: "author",
                description: [B::LocalizedMarkedUpString.new(
                  content: "committee",
                )],
              )],
              organization: organization_model(
                default_publisher, subdivisions: [subdivision],
              ),
            )]
          end

          # ---- status, copyright, dates --------------------------------------

          def status
            B::Status.new(
              stage: B::Status::Stage.new(
                content: stage_value,
                abbreviation: blank(attr("docstage-abbrev")),
              ),
              substage: substage_model,
              iteration: blank(attr("iteration")),
            )
          end

          def substage_model
            value = blank(attr("docsubstage")) || blank(attr("substage"))
            value && B::Status::Stage.new(content: value)
          end

          def copyright
            from = blank(attr("copyright-year")) || Date.today.year.to_s
            holder = blank(attr("copyright-holder")) ||
              blank(attr("publisher")) || blank(attr("pub")) ||
              default_publisher
            holder.to_s.split(/,\s*/).map do |name|
              B::Copyright.new(
                from: from,
                owner: [B::ContributionInfo.new(
                  organization: organization_model(name),
                )],
              )
            end
          end

          def dates
            list = DATETYPES.filter_map do |type|
              value = blank(attr("#{type}-date"))
              B::Date.new(type: type, at: date_at(value)) if value
            end
            @node.attributes.each do |name, value|
              name = name.to_s
              next unless name == "date" || /\Adate_\d+\z/.match?(name)

              type, date = value.to_s.split(/ /, 2)
              list << B::Date.new(type: type, at: date_at(date)) if type && date
            end
            rev = blank(attr("revdate"))
            list << B::Date.new(type: "updated", at: date_at(rev)) if rev
            list
          end

          # A Relaton date value keeps the source string verbatim: the
          # generic front end writes the document's date attributes as
          # authored, timestamps included.
          def date_at(value)
            B::StringDate::Value.new(value.to_s)
          end

          def sources
            list = []
            list << B::Uri.new(content: attr("uri")) if blank(attr("uri"))
            list << B::Uri.new(type: "doi", content: attr("doi")) if
              blank(attr("doi"))
            %w(xml html pdf doc relaton).each do |type|
              value = blank(attr("#{type}-uri")) or next
              list << B::Uri.new(type: type, content: value)
            end
            list
          end

          def edition
            value = blank(attr("edition"))
            value && B::Edition.new(content: value)
          end

          def version
            draft = blank(attr("version")) || blank(attr("draft")) ||
              blank(attr("revdate"))
            draft && B::Version.new(content: draft)
          end

          def keywords
            Array(blank(attr("keywords"))).flat_map do |value|
              value.split(/,\s*/).reject(&:empty?).map do |keyword|
                ::Metanorma::Document::Relaton::Keyword.new(content: keyword)
              end
            end
          end

          def ext
            B::Ext.new(
              doctype: B::Doctype.new(content: doctype_value,
                                     abbreviation: doctype_abbreviation),
              flavor: "cc",
            )
          end
        end
      end
    end
  end
end
