# frozen_string_literal: true

RSpec.describe PoliPage do
  it "has a version string" do
    expect(PoliPage::VERSION).to be_a(String)
  end

  [PoliPage::Client, PoliPage::Resources::Render,
   PoliPage::Resources::Documents, PoliPage::Resources::Auth].each do |type|
    it "names every parameter of the public methods of #{type}" do
      splatted = (type.public_instance_methods - Object.public_instance_methods).select do |name|
        type.instance_method(name).parameters.any? { |kind, _| %i[rest keyrest].include?(kind) }
      end
      # The census reads the splat of `thumbnails` as the API's param: see its doc comment.
      expect(splatted).to eq(type == PoliPage::Resources::Documents ? [:thumbnails] : [])
    end
  end

  it "names the keywords behind the splat of thumbnails" do
    forwarded_to = PoliPage::Resources::Documents.instance_method(:thumbnail_options)

    expect(forwarded_to.parameters).to eq([%i[key width], %i[key format], %i[key quality], %i[key pages]])
  end
end
