# frozen_string_literal: true

RSpec.describe Relaton::CommonProfile::GeographicLocation do
  it "is invalid where it states neither its position nor its time zone" do
    bare = described_class.new
    errors = bare.validate
    expect(errors).to include(an_instance_of(Relaton::CommonProfile::Error))
    expect { bare.validate! }.to raise_error(Lutaml::Model::ValidationError)
  end

  it "is valid where it states its geographic position" do
    expect(described_class.new(geo: "geo:46.2044,6.1432").validate)
      .to be_empty
  end

  it "is valid where it states its time zone" do
    expect(described_class.new(time_zone: "Europe/Zurich").validate)
      .to be_empty
  end

  it "is valid where it states both" do
    both = described_class.new(geo: "geo:46.2044,6.1432",
                               time_zone: "Europe/Zurich")
    expect(both.validate).to be_empty
    expect(both.to_json)
      .to eq('{"@type":"GeographicLocation","geo":"geo:46.2044,6.1432",' \
             '"timeZone":"Europe/Zurich"}')
  end
end
