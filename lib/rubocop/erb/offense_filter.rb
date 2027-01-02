# frozen_string_literal: true

module RuboCop
  module Erb
    module OffenseFilter
      def add_offense(
        node_or_range,
        ...
      )
        return if processed_source.is_a?(ERBSource) &&
                  !processed_source.reportable_range?(range_from_node_or_range(node_or_range))

        super
      end
    end

    Cop::Base.prepend(OffenseFilter)
  end
end
