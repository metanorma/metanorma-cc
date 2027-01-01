# frozen_string_literal: true

require "date"
require "liquid"
require "metanorma/document/builder"

module Metanorma
  module Cc
    module Document
      # The CC document builder: the generic document vocabulary with the
      # CC bibliographic record (the CalConnect identity, its
      # docid_template identifier and extension), the floating-title
      # foreword, and the generic title-list classification of terms,
      # definitions and references sections.
      class Builder < ::Metanorma::Document::Builder
        S = ::Metanorma::Standoc::Document::Sections
        T = ::Metanorma::Standoc::Document::Terms

        autoload :Bibdata, "#{__dir__}/builder/bibdata"

        PREFACE_CLAUSE_TYPES = %w[
          foreword acknowledgements executivesummary abstract
        ].freeze

        def build_body(root, body)
          root.preface ||= S::Preface.new
          root.sections.clause ||= []
          @eref_status_noted = {}
          prefetch_bibliography(body)
          first_section = body.index do |node|
            node.is_a?(CORE::SectionElement)
          end || body.length
          leading = body[0...first_section]
          rest = body[first_section..] || []
          bibliographies = []
          preamble = []
          leading.each do |node|
            if node.is_a?(CORE::Bibliography)
              bibliographies << node
            elsif attribute_entry_paragraph?(node)
              @pending_section_anchor ||= node.id.to_s unless
                node.id.to_s.empty?
            elsif comment?(node) || node.is_a?(CORE::FrontmatterBlock) ||
                (node.is_a?(CORE::HeaderElement) && node.document_title?)
              next
            else
              preamble << node
            end
          end
          add_foreword(root, preamble) if preamble_content?(preamble)
          populate_sections(
            root.sections,
            rest.reject { |node| comment?(node) },
            "document", root_level: true,
          )
          bibliographies.each do |node|
            add_bibliography(node, root.sections, "document/bibliography")
          end
          root.bibliography = nil if empty_bibliography?(root.bibliography)
          root
        end

        private

        def bibliography_data(document)
          Bibdata.build(@node, converter: @converter)
        end

        # ---- preamble ------------------------------------------------------

        # A source attribute entry Ceradoc left as a paragraph (for example
        # `:sectnums!:` before the introduction) is not document text.
        def attribute_entry_paragraph?(node)
          node.is_a?(CORE::ParagraphBlock) &&
            node.content.to_s.strip.match?(/\A:[^:\s]+!?:\z/)
        end

        def preamble_content?(leading)
          leading.any? do |node|
            !node.is_a?(CORE::ReviewerBlock) &&
              !node.is_a?(CORE::SidebarBlock)
          end
        end

        # ---- boilerplate ---------------------------------------------------

        def boilerplate_for(root)
          path = boilerplate_template_path or return nil
          rendered = Liquid::Template.parse(
            File.read(path, encoding: "UTF-8"),
          ).render(boilerplate_template_vars(root))
          boilerplate_model(rendered)
        end

        def boilerplate_template_path
          path = Metanorma::Cc.configuration.boilerplate
          path && File.file?(path) ? path : nil
        end

        def boilerplate_template_vars(root)
          copyright = Array(root.bibdata&.copyright).first
          year = copyright&.from.to_s
          year = Date.today.year.to_s if year.empty?
          {
            "docyear" => year,
            "unpublished" => unpublished_stage?,
            "blank" => "",
          }
        end

        def unpublished_stage?
          stages = Array(Metanorma::Cc.configuration.published_stages)
          stages = ["published"] if stages.empty?
          !stages.map { |stage| stage.to_s.downcase }
            .include?(builder_stage.downcase)
        end

        def builder_stage
          configured = Metanorma::Cc.configuration.default_stage.to_s
          attribute_value_of("status") || attribute_value_of("docstage") ||
            (configured.empty? ? nil : configured) || "published"
        end

        def attribute_value_of(name)
          value = @node&.attr(name).to_s
          value.empty? ? nil : value
        end

        def boilerplate_model(rendered)
          core = ::Metanorma::Document::Builder::Source.parse(
            rendered, format: :asciidoc, resolve_includes: false,
          )
          boilerplate = ::Metanorma::Standoc::Document::Boilerplate.new
          Array(core.children).each_with_index do |node, index|
            next unless node.is_a?(CORE::SectionElement)

            element = node.title.to_s.strip
            attr_name = element.tr("-", "_").to_sym
            next unless boilerplate.class.attributes.key?(attr_name)

            append(boilerplate, element,
                   boilerplate_statement(node,
                                         "document/boilerplate/#{index}"))
          end
          boilerplate
        end

        def boilerplate_statement(node, path)
          statement = S::ContentSection.new
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              append(statement, "clause",
                     boilerplate_clause(child, "#{path}/#{index}"))
            elsif child.is_a?(CORE::ParagraphBlock)
              append(statement, "p",
                     paragraph(child, "#{path}/#{index}", authored: false))
            else
              block(statement, child, "#{path}/#{index}")
            end
          end
          statement
        end

        def boilerplate_clause(node, path)
          clause = S::ContentSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "normative", inline_header: false,
          )
          anchor = node.id.to_s
          clause.anchor = anchor unless anchor.empty?
          title = node.title.to_s.strip
          title = "" if title == "{blank}"
          clause.title = title_element_from_text(title) unless title.empty?
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::ParagraphBlock)
              append(clause, "p",
                     paragraph(child, "#{path}/#{index}", authored: false))
            else
              block(clause, child, "#{path}/#{index}")
            end
          end
          clause
        end

        def add_foreword(root, nodes)
          foreword = S::Foreword.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "informative",
          )
          first = nodes.first
          title = first.respond_to?(:title) ? first.title.to_s.strip : ""
          title = document_label("foreword") || "Foreword" if title.empty?
          foreword.title = title_element_from_text(title)
          nodes.each_with_index do |node, index|
            block(foreword, node, "document/foreword/#{index}")
          end
          root.preface.foreword = foreword
        end

        # ---- sections ------------------------------------------------------

        def populate_sections(container, nodes, path, root_level: false)
          stack = []
          loose = nil
          consumed = {}.compare_by_identity
          footnotes = figure_footnote_paragraphs(nodes, consumed)
          register_figure_footnotes(footnotes)
          nodes.each_with_index do |node, index|
            next if comment?(node) || consumed[node]

            at = "#{path}/#{index}"
            if node.is_a?(CORE::FrontmatterBlock)
              next
            elsif node.is_a?(CORE::Bibliography)
              add_bibliography(node, container, at)
            elsif node.is_a?(CORE::HeaderElement) && node.document_title?
              next
            elsif node.is_a?(CORE::SectionElement) ||
                node.is_a?(CORE::HeaderElement)
              level = node.level || 1
              stack.pop while stack.any? && stack.last[0] >= level
              top_level = stack.empty?
              pending = @pending_section_anchor
              @pending_section_anchor = nil
              if add_typed_section(node, at, container,
                                   root_level && top_level, pending)
                next
              end

              parent = stack.last&.last ||
                (container if container.is_a?(clause_class))
              section = section_model(node, at, parent)
              section.anchor = pending if pending && authored_anchor(node).nil?
              append(top_level ? container : stack.last[1], "clause", section)
              populate_sections(
                section,
                Array(node.children).reject { |child| comment?(child) },
                "#{at}/children",
              )
              stack << [level, section]
            elsif node.is_a?(CORE::PreambleElement)
              children = Array(node.children)
              if children.empty? && !node.content.to_s.empty?
                children = [CORE::ParagraphBlock.new(id: node.id,
                                                     content: node.content)]
              end
              populate_sections(container, children, "#{at}/children")
            else
              target = stack.last&.last
              target ||= container if container.is_a?(clause_class)
              unless target
                loose ||= append(container, "clause",
                                 clause_class.new(id: id(CORE::SectionElement.new, "#{path}/preamble")))
                target = loose
              end
              block(target, node, at)
            end
          end
        end

        def add_typed_section(node, at, container, top_level, pending = nil)
          type = clause_type(node)
          return false unless type

          case type.type
          when "introduction"
            return false unless top_level

            add_introduction(node, at, pending)
            true
          when "foreword"
            return false unless top_level

            add_foreword_section(node, at, pending)
            true
          when "terms"
            add_terms(container, node, at)
            true
          when "definitions"
            append(container, "definitions",
                   build_definitions_section(node, type.variant, at))
            true
          when "normative-references"
            append(container, "references",
                   build_references_section(node, nil, at, normative: true))
            true
          when "bibliography"
            add_document_bibliography(node, at)
            true
          else
            false
          end
        end

        def add_introduction(node, at, pending = nil)
          intro = S::Introduction.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: attribute_value(node, "obligation") || "informative",
          )
          anchor = authored_anchor(node) || pending
          intro.anchor = anchor if anchor
          intro.title = section_title_element(node, at)
          populate_sections(
            intro,
            Array(node.children).reject { |child| comment?(child) },
            "#{at}/children",
          )
          @root.preface ||= S::Preface.new
          @root.preface.introduction = intro
        end

        def add_foreword_section(node, at, pending = nil)
          foreword = S::Foreword.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: attribute_value(node, "obligation") || "informative",
          )
          anchor = authored_anchor(node) || pending
          foreword.anchor = anchor if anchor
          foreword.title = section_title_element(node, at)
          populate_sections(
            foreword,
            Array(node.children).reject { |child| comment?(child) },
            "#{at}/children",
          )
          @root.preface ||= S::Preface.new
          @root.preface.foreword = foreword
        end

        # ---- terms and definitions -----------------------------------------

        def add_terms(container, node, at)
          terms = build_terms(node, at)
          if Array(terms.term_sections).any? && Array(terms.terms).empty?
            append(container, "clause", terms_to_clause(terms))
          else
            append(container, "terms", terms)
          end
        end

        def terms_to_clause(terms)
          clause = S::ClauseSection.new(
            id: terms.id,
            anchor: terms.anchor,
            obligation: "normative",
            type: "terms",
            title: terms.title,
          )
          Array(terms.term_sections).each do |child|
            append(clause, "terms", child)
          end
          Array(terms.definitions).each do |child|
            append(clause, "definitions", child)
          end
          clause
        end

        def build_terms(node, at)
          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: attribute_value(node, "obligation") || "normative",
          )
          anchor = authored_anchor(node)
          terms.anchor = anchor if anchor
          terms.title = section_title_element(node, at)
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              add_terms_child(terms, child, "#{at}/#{index}")
            else
              block(terms, child, "#{at}/#{index}")
            end
          end
          terms
        end

        def add_terms_child(terms, node, at)
          style = attribute_value(node, "style").to_s
          type = clause_type(node)
          if style == ".nonterm"
            append(terms, "clause", build_clause_section(node, at))
          elsif style == ".terms"
            append(terms, "terms", build_terms(node, at))
          elsif style == ".boilerplate"
            append(terms, "clause",
                   build_clause_section(node, at, type: "boilerplate"))
          elsif type&.type == "definitions"
            append(terms, "definitions",
                   build_definitions_section(node, type.variant, at))
          elsif term_contains_subclauses?(node) && style != ".term"
            append(terms, "terms", build_terms(node, at))
          elsif type&.type == "terms"
            append(terms, "clause", build_clause_section(node, at))
          else
            append(terms, "term", build_term(node, at))
          end
        end

        def build_clause_section(node, at, type: nil)
          section = section_model(node, at, nil)
          section.type = type if type
          populate_sections(
            section,
            Array(node.children).reject { |child| comment?(child) },
            "#{at}/children",
          )
          section
        end

        def term_contains_subclauses?(node)
          children = Array(node.children).reject { |child| comment?(child) }
          return false unless children.any?(CORE::SectionElement)

          children.first.is_a?(CORE::SectionElement) ||
            attribute_value(node, "style").to_s == ".grouping"
        end

        def build_definitions_section(node, variant, at)
          definitions = S::DefinitionSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: attribute_value(node, "obligation") || "normative",
          )
          anchor = authored_anchor(node)
          definitions.anchor = anchor if anchor
          type = variant || definitions_variant(node)
          definitions.type = type if type
          definitions.title = section_title_element(node, at)
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              child_type = clause_type(child)
              child_variant =
                child_type&.type == "definitions" ? child_type.variant : nil
              append(definitions, "definitions",
                     build_definitions_section(child, child_variant,
                                               "#{at}/#{index}"))
            else
              block(definitions, child, "#{at}/#{index}")
            end
          end
          definitions
        end

        def definitions_variant(node)
          type = clause_type(node)
          type&.type == "definitions" ? type.variant : nil
        end

        def build_term(node, at)
          term = T::Term.new
          anchor = authored_anchor(node)
          if anchor
            term.id = anchor
            term.anchor = anchor
          else
            term.id = "_#{Metanorma::Utils.random_uuid}"
          end
          term.preferred = [term_designation(node, at)]
          definition = build_term_definition(node, at)
          term.definition = [definition] if definition
          term
        end

        def term_designation(node, at)
          name = T::TermNameElement.new
          title_nodes = Array(node.title_children)
          if title_nodes.any?
            inline_content(name, node, "#{at}/title", children: title_nodes)
          else
            text = title_text(node.title.to_s)
            append(name, "#text", text) unless text.empty?
          end
          T::Designation.new(
            expression: T::TermExpression.new(name: [name]),
          )
        end

        def build_term_definition(node, at)
          paragraphs = Array(node.children).select do |child|
            child.is_a?(CORE::ParagraphBlock)
          end
          return nil if paragraphs.empty?

          verbal = T::VerbalExpression.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          paragraphs.each_with_index do |child, index|
            append(verbal, "p",
                   paragraph(child, "#{at}/definition/#{index}/p",
                             authored: false))
          end
          T::TermDefinition.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            verbalexpression: verbal,
          )
        end

        # ---- bibliography --------------------------------------------------

        def bibliography
          @bibliography ||= ::Metanorma::Document::Builder::Bibliography.new(
            @converter, @node, attachments: @extension_attachments,
          )
        end

        def bibitems
          @bibitems ||= {}
        end

        def resolve_entry(entry)
          @resolved_entries ||= {}
          key = entry.anchor_name.to_s
          @resolved_entries[key] ||= begin
            item = smartformat_bibitem(bibliography.resolve(entry))
            bibitems[key] = item
            item
          end
        end

        def smartformat_bibitem(item)
          Array(item.title).each { |title| smartformat_bib_field(title) }
          Array(item.abstract).each { |abstract| smartformat_bib_field(abstract) }
          Array(item.docidentifier)
            .each { |identifier| smartformat_bib_field(identifier) }
          if item.docnumber.is_a?(String)
            formatted = smartformat_bib_string(item.docnumber)
            item.docnumber = formatted unless formatted == item.docnumber
          end
          Array(item.relation).each do |relation|
            smartformat_bibitem(relation.bibitem) if relation.bibitem
          end
          item
        end

        def smartformat_bib_field(field)
          content = field.content
          return unless content.is_a?(String)

          formatted = smartformat_bib_string(content)
          field.content = formatted unless formatted == content
        end

        def smartformat_bib_string(text)
          smartquotes? ? Metanorma::Utils.smartformat(text) :
            dumbquote_typography(text)
        end

        def prefetch_bibliography(nodes)
          Array(nodes).each do |node|
            case node
            when CORE::BibliographyEntry
              resolve_entry(node)
            when CORE::Bibliography
              Array(node.entries).each { |entry| resolve_entry(entry) }
            end
            next unless node.is_a?(CORE::DocumentElement) ||
              node.is_a?(CORE::SectionElement) ||
              node.is_a?(CORE::Block)

            prefetch_bibliography(node.children)
          end
        end

        def reference_citation(target)
          item = bibitems[target.to_s] or return nil
          formatted_citeas_identifier(citeas_identifier(item))
        end

        def add_bibliography(node, container, at)
          type = generic_sectiontype(node.title.to_s)
          normative = type && type.type == "normative-references"
          if normative
            append(container, "references",
                   build_references_section(node, node.title.to_s, at,
                                            normative: true))
          else
            add_document_bibliography(node, at)
          end
        end

        def add_document_bibliography(node, at)
          @root.bibliography ||= S::BibliographySection.new
          append(@root.bibliography, "references",
                 build_references_section(node, node.title.to_s, at,
                                          normative: false))
        end

        def build_references_section(node, title, at, normative:)
          section = S::StandardReferencesSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            normative: normative,
            obligation: "informative",
          )
          anchor = node.is_a?(CORE::SectionElement) ? authored_anchor(node) : nil
          section.anchor = anchor if anchor
          title = node.title.to_s if title.nil? && node.respond_to?(:title)
          label = document_label(
            normative ? "normref" : "bibliography",
          ).to_s.strip
          title = label unless label.empty?
          title = title.to_s.strip
          section.title = title_element_from_text(title) unless title.empty?
          section.references = bibliography_entries(node).map do |entry|
            resolve_entry(entry)
          end
          section
        end

        def bibliography_entries(node)
          if node.is_a?(CORE::Bibliography)
            return Array(node.entries)
          end

          Array(node.children).each_with_index.filter_map do |child, index|
            if child.is_a?(CORE::BibliographyEntry)
              child
            elsif child.is_a?(CORE::ParagraphBlock)
              # A plain paragraph in a references section: its entries were
              # not split off by the source adapter.
              nil
            end
          end
        end

        def empty_bibliography?(bibliography)
          bibliography.nil? ||
            (Array(bibliography.references).empty? &&
              Array(bibliography.clause).empty?)
        end

        # ---- section classification ---------------------------------------

        def section_model(node, at, parent)
          section = super
          section.obligation ||= "normative"
          type = clause_type(node)
          if type&.type == "scope" && section.class.attributes.key?(:type)
            section.type = "scope"
          end
          section
        end

        def clause_type(node)
          heading = attribute_value(node, "heading")
          label = heading && !heading.strip.empty? ? heading : section_title(node)
          type = generic_sectiontype(label)
          return type if type

          %w(type style).each do |name|
            value = attribute_value(node, name).to_s.strip.sub(/\A\./, "")
            next if value.empty?

            entry = ::Metanorma::Document::ClauseTypes.default.entry_for_type(value)
            return entry if entry
          end
          nil
        end

        def section_title(node)
          raw = node.respond_to?(:title) ? node.title.to_s : node.content.to_s
          raw.gsub(%r{<index>.*?</index>}m, "")
            .gsub(%r{<fn[^<>]*>.*?</fn>}m, "")
            .gsub(/<[^<>]+>/, "")
            .strip.downcase.sub(/\.\z/, "")
        end

        def generic_sectiontype(label)
          text = normalize_label(label)
          return nil if text.empty?

          config = Metanorma::Cc.configuration
          return entry("terms") if titles_include?(config.termsdefs_titles, text)
          if titles_include?(config.symbols_titles, text)
            return entry("definitions", definitions_variant_for(text))
          end
          if titles_include?(config.normref_titles, text)
            return entry("normative-references")
          end
          return entry("bibliography") if
            titles_include?(config.bibliography_titles, text)

          case text
          when "scope" then entry("scope")
          when "introduction" then entry("introduction")
          when "foreword" then entry("foreword")
          when "acknowledgements", "acknowledgments"
            entry("acknowledgements")
          when "abstract" then entry("abstract")
          when "executive summary", "executive-summary", "executive_summary"
            entry("executive-summary")
          end
        end

        def definitions_variant_for(text)
          case text
          when "symbols" then "symbols"
          when "abbreviated terms", "abbreviations"
            "abbreviated_terms"
          end
        end

        def normalize_label(label)
          label.to_s.gsub(/\s+/, " ").strip.downcase.sub(/\.\z/, "").strip
        end

        def titles_include?(titles, text)
          Array(titles).any? { |title| normalize_label(title) == text }
        end

        def entry(type, variant = nil)
          ::Metanorma::Document::ClauseTypes::Entry.new(
            type: type, element: nil, attributes: {}, variant: variant,
            language: "en",
          )
        end

        def attribute_value(node, name)
          Array(node.attributes&.entries).each do |item|
            item.key.to_s == name.to_s and return item.value.to_s
          end
          nil
        end

        # ---- titles --------------------------------------------------------

        def section_title_element(node, at)
          title_nodes = Array(node.title_children)
          if title_nodes.any?
            title = C::Inline::TitleWithAnnotationElement.new
            with_smartquotes_state do
              inline_content(title, node, "#{at}/title",
                             children: title_nodes)
            end
            return title unless empty_title?(title)
          end
          title_element_from_text(node.title || node.content || "")
        end

        def title_element_from_text(text)
          title = C::Inline::TitleWithAnnotationElement.new
          value = title_text(text)
          append(title, "#text", value) unless value.empty?
          title
        end
      end
    end
  end
end
