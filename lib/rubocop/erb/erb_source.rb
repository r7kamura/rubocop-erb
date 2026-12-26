# frozen_string_literal: true

require 'delegate'

module RuboCop
  module Erb
    class ERBSource < ProcessedSource
      attr_reader :template_source

      def initialize(
        template_source,
        ...
      )
        # Parser's buffer converts CRLF to LF, so do the same to share its positions.
        @template_source = template_source.gsub("\r\n", "\n")

        super(...)

        @comments = (comments + erb_comment_directives).sort_by { |comment| comment.source_range.begin_pos }
      end

      def comment_config
        @comment_config ||= CommentConfig.new(DirectiveSource.new(self))
      end

      # Replay ordered replacements in reverse so offsets stay relative to the
      # original tag. Indentation changes outside tags need no delimiter check.
      def preserves_delimiters?(replacements)
        groups = replacements.group_by { |range, _| erb_tag_at(range.begin_pos) }
        groups.all? do |tag, edits|
          if tag
            preserves_tag?(*tag, edits)
          else
            edits.all? do |range, text|
              template_source[range.begin_pos...range.end_pos].strip.empty? && text.to_s.strip.empty?
            end
          end
        end
      end

      # @return [Boolean] whether the buffer range lies entirely within the Ruby
      #   content (between the delimiters) of a single ERB tag
      def range_within_ruby_content?(
        begin_pos,
        end_pos
      )
        _, closing = erb_tag_at(begin_pos)
        !closing.nil? && end_pos <= closing.begin_pos
      end

      private

      # `<%#` (or `<%#-`) on its own line, with the directive on the next line.
      def bare_directive?(lines)
        lines.first.last.match?(/\A#-?[ \t]*\z/) &&
          lines[1]&.last&.match?(/\A[ \t]*rubocop:/)
      end

      # @return [Array(Array(Integer, String))] each line of the comment, as its
      #   offset from the opening `#` and its text without the trailing newline
      def comment_lines(
        begin_pos,
        end_pos
      )
        lines = []
        offset = 0
        template_source[begin_pos...end_pos].each_line do |line|
          lines << [offset, line.chomp]
          offset += line.length
        end
        lines
      end

      def delimiters(text)
        Herb.lex(text).value.select { |token| %w[TOKEN_ERB_START TOKEN_ERB_END].include?(token.type) }
      end

      def directive_comment(
        lines,
        index,
        comment_begin_pos
      )
        return unless directive_start?(lines, index)

        offset, line = lines[index]
        offset += line.index('#') if index.positive?
        end_offset, end_line = lines[directive_end_index(lines, index)]
        range = ERBCommentRange.new(buffer,
                                    comment_begin_pos + offset,
                                    comment_begin_pos + end_offset + end_line.length,
                                    template_source)
        Parser::Source::Comment.new(range)
      end

      # A directive is recognized only where it starts a line of the comment:
      # right after `<%#`, with an optional `-` trim marker, or after a `#`
      # at the start of a line inside a multi-line comment. A mention inside
      # explanatory text, such as `<%# Example: # rubocop:disable ... %>`,
      # is not a directive.
      def directive_comments(
        opening,
        closing
      )
        comment_begin_pos = opening.end_pos - 1
        lines = comment_lines(comment_begin_pos, closing.begin_pos)
        lines.each_index.filter_map do |index|
          directive_comment(lines, index, comment_begin_pos)
        end
      end

      # A cop list wrapped over several lines continues while a line ends
      # with a comma. Anything after that is explanatory text, not part of
      # the directive.
      def directive_end_index(
        lines,
        index
      )
        index += 1 if index.zero? && bare_directive?(lines)
        while lines[index].last.rstrip.end_with?(',') &&
              lines[index + 1] &&
              !directive_start?(lines, index + 1)
          index += 1
        end
        index
      end

      def directive_start?(
        lines,
        index
      )
        line = lines[index].last
        if index.zero?
          line.match?(/\A#-?[ \t]*rubocop:/) || bare_directive?(lines)
        else
          line.match?(/\A[ \t]*#[ \t]*rubocop:/)
        end
      end

      def erb_comment?(opening)
        template_source[opening.end_pos - 1] == '#'
      end

      def erb_comment_directives
        return [] unless template_source.include?('rubocop:')

        erb_tag_pairs.flat_map do |opening, closing|
          erb_comment?(opening) ? directive_comments(opening, closing) : []
        end
      end

      # @return [Array(Parser::Source::Range, Parser::Source::Range), nil] the opening
      #   and closing delimiters of the tag whose Ruby content starts at or before the position
      def erb_tag_at(position)
        tag = erb_tags.bsearch { |_, closing| closing.end_pos > position }
        tag if tag && tag.first.end_pos <= position
      end

      # Index the boundaries of tags once, in the character coordinates used by RuboCop.
      def erb_tag_pairs
        @erb_tag_pairs ||= delimiters(template_source).each_cons(2).filter_map do |opening, closing|
          next unless opening.type == 'TOKEN_ERB_START' && closing.type == 'TOKEN_ERB_END'

          [token_range(opening), token_range(closing)]
        end
      end

      def erb_tags
        @erb_tags ||= erb_tag_pairs.reject { |opening, _| erb_comment?(opening) }
      end

      def preserves_tag?(
        opening,
        closing,
        edits
      )
        start = opening.begin_pos
        tag = template_source[start...closing.end_pos]
        edits.reverse_each do |range, replacement|
          tag[(range.begin_pos - start)...(range.end_pos - start)] = replacement.to_s
        end

        tokens = delimiters(tag)
        tokens.size == 2 &&
          tokens.first.type == 'TOKEN_ERB_START' && tokens.first.range.from.zero? &&
          tokens.first.value == template_source[start...opening.end_pos] &&
          tokens.last.type == 'TOKEN_ERB_END' && tokens.last.range.to == tag.bytesize &&
          tokens.last.value == template_source[closing.begin_pos...closing.end_pos]
      end

      # Herb ranges are byte offsets, while the parser buffer uses character offsets.
      def token_range(token)
        begin_pos, end_pos = [token.range.from, token.range.to].map do |byte_offset|
          template_source.byteslice(0, byte_offset).length
        end
        Parser::Source::Range.new(buffer, begin_pos, end_pos)
      end

      class ERBCommentRange < Parser::Source::Range
        attr_reader :source

        def initialize(
          buffer,
          begin_pos,
          end_pos,
          template_source
        )
          # Blank the `-` of a trim marker (`<%#- rubocop:disable ... -%>`)
          # so RuboCop sees an ordinary directive comment. Replacing it with
          # a space keeps every following position unchanged.
          @source = template_source[begin_pos...end_pos]
                    .sub(/\A#-(?=[ \t]*(?:rubocop:|\n))/) { '# ' }
          super(buffer, begin_pos, end_pos)
        end
      end
      private_constant :ERBCommentRange

      class DirectiveSource < SimpleDelegator
        def [](...)
          lines.[](...)
        end

        # CommentConfig looks at the lines between a `disable-next`
        # directive and the next statement, and treats a blank line as
        # detaching it. In the extracted Ruby every line of a multi-line
        # ERB comment is blank, so show it the template lines instead.
        def lines
          @lines ||= template_source.lines.map(&:chomp)
        end

        def raw_source
          template_source
        end
      end
      private_constant :DirectiveSource
    end
  end
end
