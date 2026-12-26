# frozen_string_literal: true

require 'yaml'

RSpec.describe RuboCop::Erb::Plugin do
  let(:config) do
    YAML.load_file(described_class.new.rules(nil).value)
  end

  let(:patterns) do
    config.values.flat_map do |cop_config|
      cop_config.values_at('Exclude', 'Include').compact.flatten
    end
  end

  it 'includes .erb and .herb files in AllCops' do
    expect(config.dig('AllCops', 'Include')).to all(
      satisfy do |pattern|
        match_pattern?(pattern, 'app/views/posts/index.html.erb') &&
          match_pattern?(pattern, 'app/views/posts/index.html.herb')
      end
    )
  end

  it 'applies every pattern to both .erb and .herb files' do
    expect(patterns).not_to be_empty
    expect(patterns).to all(
      satisfy do |pattern|
        match_pattern?(pattern, 'app/views/posts/index.html.erb') &&
          match_pattern?(pattern, 'app/views/posts/index.html.herb')
      end
    )
  end

  it 'does not apply any pattern to Ruby or .herb.yml files' do
    expect(patterns).to all(
      satisfy do |pattern|
        !match_pattern?(pattern, 'app/models/post.rb') &&
          !match_pattern?(pattern, 'app/views/posts/index.herb.yml')
      end
    )
  end

  def match_pattern?(
    pattern,
    path
  )
    File.fnmatch?(pattern, path, File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH)
  end
end
