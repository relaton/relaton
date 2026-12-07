# frozen_string_literal: true

module Relaton
  module CommonProfile
    # The readers that write a profile document out of a source a standards
    # body or the organizational register of relaton publishes: the vCard 4.0
    # file an SDO states its own record as, and the register of units. Each
    # reader writes one {Organization} document per record it reads and
    # reports what it did not carry ({Report}).
    #
    #   Relaton::CommonProfile::Converters::FromVcf.convert("input.vcf", "out")
    #   Relaton::CommonProfile::Converters::FromRegister.convert("reg", "out")
    module Converters
      autoload :Report, "relaton/common_profile/converters/report"
      autoload :FromVcf, "relaton/common_profile/converters/from_vcf"
      autoload :FromRegister, "relaton/common_profile/converters/from_register"
    end
  end
end
