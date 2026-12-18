require "webmock/rspec"

# The API tier is on by default (relaton#843) and would send every Db the
# suite builds to api.relaton.org; the suite keeps it off and the API tests
# stub the endpoint with WebMock.
ENV.delete "RELATON_API_HOST"
ENV["RELATON_USE_API"] = "0"

RSpec.configure do |config|
  config.before(:each) do
    WebMock.reset!
    WebMock.disable_net_connect!
  end
end
