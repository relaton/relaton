# frozen_string_literal: true

RSpec.describe Relaton::CommonProfile::Status do
  it "accepts the stated and the inferred certainty" do
    %w[stated inferred].each do |certainty|
      assignment = described_class.new(value: "active", certainty: certainty)
      expect(assignment.validate).to be_empty
    end
  end

  it "rejects a certainty of no value of the enumeration" do
    assignment = described_class.new(value: "active", certainty: "guessed")
    expect(assignment.validate).to include(
      an_instance_of(Lutaml::Model::InvalidValueError),
    )
    expect { assignment.validate! }
      .to raise_error(Lutaml::Model::ValidationError)
  end

  it "requires a value" do
    bare = described_class.new
    expect(bare.validate).to include(
      an_instance_of(Lutaml::Model::RequiredAttributeMissingError),
    )
  end

  it "surfaces a status certainty of an organization in its validation" do
    organization = Relaton::CommonProfile::Organization.new(
      uid: "https://standards.example.org/directory/jtc1",
    )
    organization.status << described_class.new(value: "active",
                                               certainty: "guessed")
    expect(organization.validate).to include(
      an_instance_of(Lutaml::Model::InvalidValueError),
    )
  end
end
