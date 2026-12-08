# frozen_string_literal: true

module Relaton
  module VProfile
    # The readers that write a profile document out of a source a standards
    # body or the organizational register of relaton publishes: the vCard 4.0
    # file an SDO states its own record as, and the register of units. Each
    # reader writes one document per resource it reads and reports what it
    # did not carry ({Report}): the register readers write one
    # {Organization} document per unit, and the persons reader writes, from
    # the same records, the {Person}, {PersonalName}, {Affiliation} and
    # {AffiliationRole} documents of the persons the register names.
    #
    #   Relaton::VProfile::Converters::FromVcf.convert("input.vcf", "out")
    #   Relaton::VProfile::Converters::FromRegister.convert("reg", "out")
    #   Relaton::VProfile::Converters::FromRegisterPersons.convert("reg", "out")
    module Converters
      autoload :Report, "relaton/vprofile/converters/report"
      autoload :FromVcf, "relaton/vprofile/converters/from_vcf"
      autoload :FromRegister, "relaton/vprofile/converters/from_register"
      autoload :FromRegisterPersons,
               "relaton/vprofile/converters/from_register_persons"
    end
  end
end
