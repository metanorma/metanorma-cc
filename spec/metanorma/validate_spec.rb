require "spec_helper"
require "fileutils"
require "json"

RSpec.describe Metanorma::Cc do
  it "Warns of illegal doctype" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :doctype: pizza

      text
    INPUT
    expect(File.read("test.diagnostics.json")).to include("pizza is not a legal document type")
  end

  it "Warns of illegal status" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :status: pizza

      text
    INPUT
    expect(File.read("test.diagnostics.json")).to include("pizza is not a recognised status")
  end

  it "does not validate section ordering if the docuemnt is advisory" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :doctype: advisory


      == Terms and Abbreviations

      === Symbols and Abbreviated Terms

      == Symbols and Abbreviated Terms
    INPUT
    expect(File.read("test.diagnostics.json")).not_to include("only one Symbols and Abbreviated Terms section in the standard")
  end

  it "Style warning if two Symbols and Abbreviated Terms sections" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      == Terms and Abbreviations

      === Symbols and Abbreviated Terms

      == Symbols and Abbreviated Terms
    INPUT
    expect(File.read("test.diagnostics.json")).to include("Only one Symbols and Abbreviated Terms section in the standard")
  end

  it "Style warning if Symbols and Abbreviated Terms contains extraneous matter" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(File.read("test.diagnostics.json")).to include("Symbols and Abbreviated Terms can only contain a definition list")
  end

  it "Warning if do not start with scope or introduction" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      Foreword

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(File.read("test.diagnostics.json")).to include("Prefatory material must be followed by (clause) Scope")
  end

  it "Warning if introduction not followed by scope" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Introduction

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(File.read("test.diagnostics.json")).to include("Prefatory material must be followed by (clause) Scope")
  end

  it "Warning if normative references not followed by terms and definitions" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(File.read("test.diagnostics.json")).to include("Normative References must be followed by Terms and Definitions")
  end

  it "Warning if there are no clauses in the document" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Symbols and Abbreviated Terms

    INPUT
    expect(File.read("test.diagnostics.json")).to include("Document must contain clause after Terms and Definitions")
  end

  it "Warning if scope occurs after Terms and Definitions" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Clause

      == Scope

    INPUT
    expect(File.read("test.diagnostics.json")).to include("Scope must occur before Terms and Definitions")
  end

  it "Warning only once if scope occurs after Terms and Definitions" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Clause

      == Scope

      == Another clause

    INPUT
    expect(File.read("test.diagnostics.json")
      .scan("Scope must occur before Terms and Definitions").size).to eq 1
  end

  it "No warning if scope occurs before Terms and Definitions" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Terms and Definitions

      == First clause

      == Second clause

      [appendix]
      == Annex

      [bibliography]
      == Bibliography

    INPUT
    expect(File.read("test.diagnostics.json"))
      .not_to include("Scope must occur before Terms and Definitions")
  end

  it "Warning if Symbols and Abbreviated Terms does not occur immediately after Terms and Definitions" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Clause

      == Symbols and Abbreviated Terms

    INPUT
    expect(File.read("test.diagnostics.json")).to include("Only annexes and references can follow clauses")
  end

  it "Warning if no normative references" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      == Terms and Definitions

      == Clause

      [appendix]
      == Appendix A

      [appendix]
      == Appendix B

      [appendix]
      == Appendix C

    INPUT
    expect(File.read("test.diagnostics.json")).to include("Document must include (references) Normative References")
  end

  it "Warning if final section is not named Bibliography" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Clause

      [appendix]
      == Appendix A

      [appendix]
      == Appendix B

      [bibliography]
      == Bibliography

      [bibliography]
      == Appendix C

    INPUT
    expect(File.read("test.diagnostics.json")).to include("There are sections after the final Bibliography")
  end

  it "Warning if final section is not styled Bibliography" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Clause

      [appendix]
      == Appendix A

      [appendix]
      == Appendix B

      == Bibliography

    INPUT
    expect(File.read("test.diagnostics.json")).to include("Section not marked up as [bibliography]!")
  end

  it "validates document against Metanorma XML schema" do
    Asciidoctor.convert(<<~"INPUT", backend: :cc, header_footer: true)
      = A
      X
      :docfile: test.adoc
      :no-pdf:

      == Clause

      [align=mid-air]
      Para
    INPUT
    diagnostics = JSON.parse(File.read("test.diagnostics.json"))["diagnostics"]
    expect(diagnostics.flat_map { |d| d.values.map(&:to_s) }.join("\n"))
      .to include('value of attribute "align" is invalid; must be equal to')
  end
end
