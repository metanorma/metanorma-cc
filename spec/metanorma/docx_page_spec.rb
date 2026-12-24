# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"

# The DOCX page header, footer, page number and logo of the old Word output
# (metanorma/metanorma#1930).
RSpec.describe Metanorma::Cc::Processor do
  def presentation
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard">
          <title language="en" type="main">Doc title</title>
          <docidentifier primary="true" type="CC">CC 9001:2026</docidentifier>
          <contributor><role type="publisher"/><organization>
            <name>CalConnect</name><abbreviation>CalConnect</abbreviation>
          </organization></contributor>
          <edition language="">2</edition>
          <copyright><from>2026</from><owner><organization>
            <name>CalConnect</name></organization></owner></copyright>
        </bibdata>
        <sections><clause id="c" displayorder="2">
          <fmt-title id="t" depth="1">1. Scope</fmt-title><p>Text.</p>
        </clause></sections>
      </metanorma>
    XML
  end

  # The parts of the DOCX the processor writes, by name.
  def parts
    @parts ||= Dir.mktmpdir do |dir|
      out = File.join(dir, "document.docx")
      described_class.new.output(presentation, "document.xml", out, :docx, {})
      Zip::File.open(out) do |zip|
        zip.entries.to_h { |e| [e.name, e.get_input_stream(&:read)] }
      end
    end
  end

  def xml_parts(kind)
    parts.keys.grep(%r{\Aword/#{kind}\d+\.xml\z})
      .map { |name| Nokogiri::XML(parts[name]) }
  end

  # The distinct lines of all headers or footers.
  def lines(kind)
    xml_parts(kind).flat_map do |part|
      part.xpath("//w:p").map { |p| p.xpath(".//w:t").map(&:text).join }
    end.reject(&:empty?).uniq
  end

  def page_fields
    xml_parts("footer").flat_map { |p| p.xpath("//w:instrText").map(&:text) }
      .map(&:strip).uniq
  end

  # The header the first page shows.
  def first_page_header
    document = Nokogiri::XML(parts["word/document.xml"])
    id = document.at_xpath("//w:sectPr/w:headerReference[@w:type='first']/@r:id",
                           "w" => document.root.namespaces["xmlns:w"],
                           "r" => document.root.namespaces["xmlns:r"]).value
    rels = Nokogiri::XML(parts["word/_rels/document.xml.rels"])
    target = rels.at_xpath("//*[@Id='#{id}']/@Target").value
    Nokogiri::XML(parts["word/#{target}"]).xpath("//w:t").map(&:text).join
  end

  it "heads the cover with the copyright line" do
    expect(first_page_header)
      .to eq "© The Calendaring and Scheduling Consortium, Inc. 2026 – All rights reserved"
  end

  it "heads the pages as the old Word output did" do
    expect(lines("header")).to contain_exactly(
      "© The Calendaring and Scheduling Consortium, Inc. 2026 – All rights reserved",
      "The Calendaring and Scheduling Consortium, Inc. CC 9001:2026"
    )
  end

  it "foots them as the old Word output did" do
    expect(lines("footer")).to contain_exactly(
      "© The Calendaring and Scheduling Consortium, Inc. 2026 – " \
      "All rights reserved"
    )
  end

  it "numbers the pages in the footer" do
    expect(page_fields).to eq ["PAGE"]
  end

  it "mirrors the footer of even pages" do
    settings = Nokogiri::XML(parts["word/settings.xml"])

    expect(settings.xpath("//w:evenAndOddHeaders").size).to eq 1
  end
end
