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

        @comments = (comments.map { |comment| trim_comment(comment) } + erb_comment_directives)
                    .sort_by { |comment| comment.source_range.begin_pos }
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

      def delimiters(text)
        Herb.lex(text).value.select { |token| %w[TOKEN_ERB_START TOKEN_ERB_END].include?(token.type) }
      end

      def erb_comment?(opening)
        template_source[opening.end_pos - 1] == '#'
      end

      def erb_comment_directives
        return [] unless template_source.include?('rubocop:')

        erb_tag_pairs.filter_map do |opening, closing|
          next unless erb_comment?(opening)

          range = ERBCommentRange.new(buffer, opening.end_pos - 1, closing.begin_pos, template_source)
          Parser::Source::Comment.new(range) if range.source.match?(/\A#\s*rubocop:/)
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

      # Herb closes each tag with a semicolon in the extracted Ruby, placed on the
      # last character of the closing delimiter. A Ruby comment that runs to the end
      # of the line therefore swallows that semicolon, and anything after the tag on
      # the same line, which makes a directive in the comment look malformed.
      # End such a comment where its tag ends.
      def trim_comment(comment)
        range = comment.source_range
        _, closing = erb_tag_at(range.begin_pos)
        return comment unless closing && range.line == closing.line && range.end_pos > closing.begin_pos

        trimmed_range = Parser::Source::Range.new(buffer, range.begin_pos, closing.begin_pos)
        Parser::Source::Comment.new(trimmed_range)
      end

      class ERBCommentRange < Parser::Source::Range
        attr_reader :source

        def initialize(
          buffer,
          begin_pos,
          end_pos,
          template_source
        )
          @source = template_source[begin_pos...end_pos]
          super(buffer, begin_pos, end_pos)
        end
      end
      private_constant :ERBCommentRange

      class DirectiveSource < SimpleDelegator
        def raw_source
          template_source
        end
      end
      private_constant :DirectiveSource
    end
  end
end
