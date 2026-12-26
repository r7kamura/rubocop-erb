# frozen_string_literal: true

require 'open3'
require 'tmpdir'

RSpec.describe RuboCop::Erb::Plugin do
  it 'preserves returns and assignments across ERB tags while correcting Ruby files' do
    template = <<~ERB
      <% greeting = lambda do %><% return 'Hi' %>ignored<% end %><%= greeting.call %>
      <% def greeting %><% x = 'Hi' %><%= x %><% end %>
    ERB

    Dir.mktmpdir do |directory|
      File.write(File.join(directory, '.rubocop.yml'), "plugins: [rubocop-erb]\n")
      File.write(File.join(directory, 'view.html.erb'), template)
      File.write(File.join(directory, 'example.rb'), <<~RUBY)
        def one
          return 1
        end

        def two
          value = 2
          value
        end
      RUBY

      output, status = Open3.capture2e(
        'rubocop', '-a', '--only', 'Style/RedundantAssignment,Style/RedundantReturn',
        'view.html.erb', 'example.rb', chdir: directory
      )

      expect(status).to be_success, output
      expect(File.read(File.join(directory, 'view.html.erb'))).to eq(template)
      expect(File.read(File.join(directory, 'example.rb')).split).to eq(%w[def one 1 end def two 2 end])
    end
  end
end
