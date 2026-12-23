require "spec_helper"
require "metanorma-core"
require "fileutils"

RSpec.describe Metanorma::Cc::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Cc::Processor)
  processor = registry.find_processor(:cc)

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  it "registers output formats against metanorma" do
    output = <<~OUTPUT
      [[:doc, "doc"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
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

  it "asks for presentation XML for :docx" do
    expect(processor.use_presentation_xml(:docx)).to be true
  end

  it "writes DOCX through Metanorma::Docx for :docx" do
    FileUtils.rm_f "test.docx"
    expect(IsoDoc::Cc::WordConvert).not_to receive(:new)
    expect(Metanorma::Docx).to receive(:convert)
      .with("<x/>", "test.docx") { |_, out| File.binwrite(out, "PK\x03\x04") }
    processor.output("<x/>", "test.xml", "test.docx", :docx)
    expect(File.binread("test.docx", 2)).to eq "PK"
  ensure
    FileUtils.rm_f "test.docx"
  end

  it "keeps :doc on the legacy WordConvert, not Metanorma::Docx" do
    FileUtils.rm_f "test.doc"
    expect(Metanorma::Docx).not_to receive(:convert)
    processor.output("<cc-standard xmlns='https://www.calconnect.org/standards/csd'><sections/></cc-standard>",
                     "test.xml", "test.doc", :doc)
    expect(File.binread("test.doc", 2)).not_to eq "PK"
  ensure
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.xml"
  end
end
