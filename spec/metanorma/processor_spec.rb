require "spec_helper"
require "metanorma-core"

RSpec.describe Metanorma::Cc::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Cc::Processor)
  processor = registry.find_processor(:cc)

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  it "registers output formats against metanorma" do
    output = <<~OUTPUT
      [[:doc, "doc"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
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

end
