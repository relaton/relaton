# frozen_string_literal: true

module Relaton
  module VProfile
    # A question together with the answer that is given to it. The
    # {PersonalInformation} uses it to carry a personal interest of a
    # person: the question names the interest and the answer states it.
    class QuestionAndAnswer < Lutaml::Model::Serializable
      # The @type member of the embedded object, naming its class, as the
      # JSON-LD representation of the profile writes it.
      attribute :embedded_type, :string, default: -> { "QuestionAndAnswer" }

      # The question. A question is present in every question and answer.
      #
      # @return [String, nil]
      attribute :question, :string, required: true

      # The answer given to the question. An answer is present in every
      # question and answer.
      #
      # @return [String, nil]
      attribute :answer, :string, required: true

      key_value do
        map "@type", to: :embedded_type, render_default: true
        map "question", to: :question
        map "answer", to: :answer
      end
    end
  end
end
