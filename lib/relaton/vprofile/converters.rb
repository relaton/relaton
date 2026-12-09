# frozen_string_literal: true

module Relaton
  module VProfile
    # The readers that write a profile document out of a source a standards
    # body or the organizational register of relaton publishes: the vCard 4.0
    # file an SDO states its own record as, and the register of units. Each
    # reader writes one document per resource it reads and reports what it
    # did not carry ({Report}): the register reader writes one
    # {Organization} document per unit.
    #
    #   Relaton::VProfile::Converters::FromVcf.convert("input.vcf", "out")
    #   Relaton::VProfile::Converters::FromRegister.convert("reg", "out")
    module Converters
      autoload :Report, "relaton/vprofile/converters/report"
      autoload :FromVcf, "relaton/vprofile/converters/from_vcf"
      autoload :FromRegister, "relaton/vprofile/converters/from_register"
    end
  end
end
