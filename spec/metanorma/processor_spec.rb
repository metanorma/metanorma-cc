require "spec_helper"
require "metanorma"
require "metanorma-core"
require "fileutils"
require "zip"

RSpec.describe Metanorma::Cc::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Cc::Processor)
  processor = registry.find_processor(:cc)

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  it "registers output formats against metanorma" do
    output = <<~OUTPUT
      [[:doc, "docx"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
    OUTPUT
    expect(processor.output_formats.sort.to_s).to be_equivalent_to output.strip
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Cc })
  end

  it "generates IsoDoc XML from a blank document" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR}
      <sections/>
      </metanorma>
    OUTPUT
    expect(strip_guid(processor.input_to_isodoc(input, nil)))
      .to be_xml_equivalent_to output
  end

  it "writes a DOCX named .docx for :doc, even when given a .doc name" do
    xml = "<metanorma xmlns='https://www.metanorma.org/ns/standoc'>" \
          "<sections><clause id='a'><p id='b'>Text</p></clause></sections>" \
          "</metanorma>"
    processor.output(xml, "test.xml", "test.doc", :doc)
    expect(File.binread("test.docx", 2)).to eq "PK"
    expect(File).not_to exist("test.doc")
  end

  it "compiles a request for doc and docx into one .docx" do
    File.write("test.adoc", "#{VALIDATING_BLANK_HDR}== Clause\n\nText\n")
    errors = Metanorma::Compile.new
      .compile("test.adoc", type: :cc, extension_keys: %i[doc docx],
                            agree_to_terms: true, install_fonts: false,
                            continue_without_fonts: true)
    expect(Array(errors)).to be_empty
    expect(Dir["test.doc*"]).to eq ["test.docx"]
    Zip::File.open("test.docx") do |zip|
      expect(zip.read("word/document.xml")).to include "Text"
    end
  end
end
