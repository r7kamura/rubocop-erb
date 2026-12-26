# frozen_string_literal: true

module RuboCop
  module Erb
    # `Lint/RedundantCopEnableDirective` looks for `enable` and `pop` in
    # `processed_source.raw_source` before inspecting directives. In an ERB
    # template that source is the extracted Ruby, where ERB comments are blank,
    # so directives written in ERB comments would be skipped. Look at the
    # template instead, which is only read by this cop.
    module RedundantCopEnableDirective
      def on_new_investigation
        return super unless processed_source.is_a?(ERBSource)

        return if processed_source.blank?

        check_extra_enables if processed_source.template_source.include?('enable')
        check_orphan_pops if processed_source.template_source.include?('pop')
      end
    end
    Cop::Lint::RedundantCopEnableDirective.prepend(RedundantCopEnableDirective)
  end
end
