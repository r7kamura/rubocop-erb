# frozen_string_literal: true

require 'open3'
require 'tmpdir'

RSpec.describe RuboCop::Erb::Plugin do
  around do |example|
    Dir.mktmpdir do |directory|
      Dir.chdir(directory) { example.run }
    end
  end

  before do
    File.write('.rubocop.yml', <<~YAML)
      plugins:
        - rubocop-erb

      AllCops:
        SuggestExtensions: false
    YAML
    File.write(file_path, source)
  end

  def run_rubocop(*arguments)
    Open3.capture2e(
      'rubocop',
      '--cache',
      'false',
      '--only',
      'Style/BlockDelimiters,Style/SingleLineDoEndBlock',
      *arguments,
      file_path
    )
  end

  shared_examples 'a file without offenses' do
    it 'reports no offenses and is not changed by autocorrection' do
      output, status = run_rubocop('--autocorrect-all')

      expect(status).to be_success, output
      expect(output).to include('1 file inspected, no offenses detected')
      expect(File.read(file_path)).to eq(source)
    end
  end

  context 'with a single-line do-end block across ERB tags' do
    let(:file_path) { 'example.html.erb' }
    let(:source) { "<%= link_to(user_path(user)) do %>Profile of <%= user.name %><% end %>\n" }

    it_behaves_like 'a file without offenses'
  end

  context 'with a multi-line brace block across ERB tags' do
    let(:file_path) { 'example.html.erb' }
    let(:source) do
      <<~ERB
        <% items.each { |item| %>
          <li><%= item %></li>
        <% } %>
      ERB
    end

    it_behaves_like 'a file without offenses'
  end

  context 'with a single-line do-end block in a Ruby file' do
    let(:file_path) { 'example.rb' }
    let(:source) { "items.each do |item| puts item end\n" }

    it 'still reports offenses' do
      output, status = run_rubocop

      expect(status).not_to be_success
      expect(output).to include('Style/BlockDelimiters', 'Style/SingleLineDoEndBlock')
    end
  end
end
