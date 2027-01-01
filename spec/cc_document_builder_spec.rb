# frozen_string_literal: true

require "bundler/setup"
require "rspec/matchers"
require "metanorma/cc"
require "metanorma/cc/converter"
require "metanorma"

RSpec.describe Metanorma::Cc::Document::Builder do
  def build_bibdata(attributes)
    node = Metanorma::Document::Builder::Attributes.new(attributes)
    converter = Metanorma::Document::Builder::FlavorConverter.for("cc", node)
    described_class::Bibdata.build(node, converter: converter)
  end

  def build_root(source)
    core = Metanorma::Document::Builder::Source.parse(source)
    node = Metanorma::Document::Builder::Attributes.from_document(
      core, backend: "cc",
    )
    converter = Metanorma::Document::Builder::FlavorConverter.for("cc", node)
    Metanorma::Document::Builder.build(
      core, root_class: Metanorma::Cc::Document::Root,
            converter: converter, node: node,
    )
  end

  it "is the builder selected for the CC document root" do
    expect(Metanorma::Document::Builder.builder_class(
             Metanorma::Cc::Document::Root,
           )).to eq(described_class)
  end

  describe "bibliographic record" do
    subject(:bibdata) do
      build_bibdata(
        "docnumber" => "18011",
        "status" => "final-draft",
        "doctype" => "standard",
        "edition" => "1",
        "copyright-year" => "2018",
        "revdate" => "2018-02-10T00:00:00Z",
        "published-date" => "2018-02-10T00:00:00Z",
        "language" => "en",
        "title" => "Date and time -- Explicit representation",
        "technical-committee" => "TC DATETIME",
      )
    end

    it "renders the docid_template identifier under the CC publisher type" do
      identifier = bibdata.docidentifier.first

      expect(identifier.content).to eq("CC/FDS 18011:2018")
      expect(identifier.type).to eq("CalConnect")
      expect(identifier.primary).to be(true)
    end

    it "carries the CalConnect author, committee and publisher contributors" do
      authors = bibdata.contributor.select do |contributor|
        contributor.role.any? { |role| role.type.to_s == "author" }
      end
      expect(authors.size).to eq(2)

      plain = authors.find { |c| Array(c.role.first.description).empty? }
      expect(plain.organization.name.first.content).to eq("CalConnect")

      committee = authors.find { |c| Array(c.role.first.description).any? }
      expect(committee.role.first.description.first.content).to eq("committee")
      subdivision = committee.organization.subdivision.first
      expect(subdivision.type).to eq("Technical committee")
      expect(subdivision.name.first.content).to eq("TC DATETIME")

      publisher = bibdata.contributor.find do |contributor|
        contributor.role.any? { |role| role.type.to_s == "publisher" }
      end
      expect(publisher.organization.name.first.content).to eq("CalConnect")
    end

    it "records the status, edition, dates, version and CC extension" do
      expect(bibdata.docnumber).to eq("18011")
      expect(bibdata.status.stage.content).to eq("final-draft")
      expect(bibdata.edition.content).to eq("1")
      expect(Array(bibdata.version).first.content)
        .to eq("2018-02-10T00:00:00Z")
      expect(bibdata.date.map { |d| [d.type, d.at.to_s] })
        .to contain_exactly(["published", "2018-02-10T00:00:00Z"],
                            ["updated", "2018-02-10T00:00:00Z"])
      expect(bibdata.ext.doctype.content).to eq("standard")
      expect(bibdata.ext.flavor).to eq("cc")
    end
  end

  describe "document body" do
    it "builds the floating-title foreword and the introduction in the preface" do
      root = build_root(<<~ADOC)
        = CC model test
        :docnumber: 18011
        :language: en
        :mn-document-class: cc

        .Foreword
        Foreword text.

        [[introduction]]
        :sectnums!:
        == Introduction

        Introduction text.

        [[scope]]
        == Scope

        Scope text.
      ADOC

      foreword = root.preface.foreword
      expect(foreword).not_to be_nil
      expect(foreword.title.to_xml).to include("Foreword")
      expect(foreword.to_xml).to include("Foreword text.")

      introduction = root.preface.introduction
      expect(introduction).not_to be_nil
      expect(introduction.title.to_xml).to include("Introduction")
      expect(introduction.to_xml).to include("Introduction text.")

      scope = root.sections.clause.find do |clause|
        clause.title.to_xml.include?("Scope")
      end
      expect(scope.obligation).to eq("normative")
    end

    it "builds terms and definition subsections as terms and definitions" do
      root = build_root(<<~ADOC)
        = CC model test
        :docnumber: 18011
        :language: en
        :mn-document-class: cc

        [[tda]]
        == Terms, definitions, symbols and abbreviations

        === Terms and definitions

        [[term-explicit]]
        ==== explicit form

        a definition

        [[symbols]]
        === Symbols

        [[symbols-general]]
        ==== General

        Symbols text.
      ADOC

      clause = root.sections.clause.find do |c|
        c.anchor == "tda" || c.title.to_xml.include?("Terms, definitions")
      end
      expect(clause.type).to eq("terms")
      terms = Array(clause.terms).first
      expect(terms).not_to be_nil
      expect(terms.title.to_xml).to include("Terms and definitions")
      term = Array(terms.terms).first
      expect(term.anchor).to eq("term-explicit")
      expect(term.preferred.first.expression.name.first.to_xml)
        .to include("explicit form")
      expect(term.definition.first.to_xml).to include("a definition")

      definitions = Array(clause.definitions).first
      expect(definitions.type).to eq("symbols")
      expect(definitions.title.to_xml).to include("Symbols")
      nested = Array(definitions.definitions).first
      expect(nested.title.to_xml).to include("General")
    end
  end
end
