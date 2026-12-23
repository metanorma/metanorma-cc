require "spec_helper"

RSpec.describe "docs/docx_content_check.md" do
  let(:path) { File.expand_path("../../docs/docx_content_check.md", __dir__) }

  it "exists and lists the losses found on the CC sample" do
    expect(File).to exist(path)
    text = File.read(path)
    expect(text).to include("cc-18011")
    expect(text).to include("docx_content_check.rb")
    expect(text).to include("Warning for Drafts")
    expect(text).to include("boilerplate-name")
    expect(text).to include("boilerplate-address")
    expect(text).to include("out_of_order").or include("Out of order")
  end
end
