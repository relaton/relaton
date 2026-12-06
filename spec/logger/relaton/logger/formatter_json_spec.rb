describe Relaton::Logger::FormatterJSON do
  context "#call" do
    it "no key" do
      expect(subject.call("severity", "datetime", "progname", "msg")).to eq(
        "{\"prog\":\"progname\",\"message\":\"msg\",\"severity\":\"severity\"}\n",
      )
    end

    it "key" do
      expect(subject.call("severity", "datetime", "progname", "msg", key: "key")).to eq(
        "{\"prog\":\"progname\",\"message\":\"msg\",\"severity\":\"severity\",\"key\":\"key\"}\n",
      )
    end

    # A log line carries whatever the fetched data held. A control character
    # comes out escaped, as the json gem reading these lines requires; the
    # native dump face let it through raw or crashed the VM (yeptris#1844)
    it "control character" do
      message = ("x" * 434) + "\x0B" + ("y" * 40)
      line = subject.call("INFO", "datetime", "relaton-db", message)
      expect(line).to include("\\u000b")
      expect(JSON.parse(line)).to eq("prog" => "relaton-db", "message" => message,
                                      "severity" => "INFO")
    end
  end
end
