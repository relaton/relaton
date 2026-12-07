# frozen_string_literal: true

RSpec.describe Relaton::CommonProfile::Contact do
  it "is abstract and is not constructed directly" do
    expect { described_class.new(availability: []) }
      .to raise_error(NotImplementedError, /abstract/)
  end

  it "is constructed as one of its specializations" do
    email = Relaton::CommonProfile::Email.new(email: "mailto:a@b.example")
    expect(email).to be_a(described_class)
    expect(email.embedded_type).to eq("Email")
  end

  it "carries the availability of the subject through the contact" do
    email = Relaton::CommonProfile::Email.new(
      email: "mailto:a@b.example",
      availability: [
        Relaton::CommonProfile::Availability.new(
          available_dates: ["09:00:00/17:00:00"],
          time_zone: "Europe/Zurich",
        ),
      ],
    )
    expect(email.availability.first.time_zone).to eq("Europe/Zurich")
    expect(email.to_json).to include(
      '"availability":[{"@type":"Availability",' \
      '"availableDates":["09:00:00/17:00:00"],"timeZone":"Europe/Zurich"}]',
    )
  end
end
