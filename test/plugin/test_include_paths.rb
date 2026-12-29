# frozen_string_literal: true

require 'helper'
require 'tmpdir'
require 'fluent/plugin/formatter_protobuf'

class IncludePathsTest < Test::Unit::TestCase
  setup do
    Fluent::Test.setup
  end

  test 'loads glob matches in sorted order after literal entries' do
    Dir.mktmpdir do |dir|
      %w[z.rb b_pb.rb a_pb.rb].each do |file|
        File.write(File.join(dir, file), <<~RUBY)
          File.open(File.join(__dir__, 'loaded'), 'a') { |io| io.puts File.basename(__FILE__) }
        RUBY
      end
      paths = ['google/protobuf/duration_pb', File.join(dir, 'z.rb'), File.join(dir, '*_pb.rb')]
      create_driver({ class_name: 'google.protobuf.Duration', include_paths: paths })

      assert_equal(%w[z.rb a_pb.rb b_pb.rb], File.readlines(File.join(dir, 'loaded'), chomp: true))
    end
  end

  test 'resolves relative globs from the plugin file for require_relative' do
    assert_nothing_raised do
      create_driver({ class_name: 'tutorial.AddressBook', include_paths: ['../../../test/proto/*_pb.rb'],
                      require_method: 'require_relative' })
    end
  end

  test 'reports the pattern if a glob matches no files' do
    error = assert_raise(Fluent::ConfigError) do
      create_driver({ class_name: 'tutorial.AddressBook', include_paths: ['missing/*_pb.rb'] })
    end
    assert_include(error.message, 'missing/*_pb.rb')
  end

  test 'resolves relative globs from the working directory for require' do
    Dir.chdir(File.expand_path('../proto', __dir__)) do
      assert_nothing_raised do
        create_driver({ class_name: 'tutorial.AddressBook', include_paths: ['*_pb.rb'] })
      end
    end
  end

  test 'keeps literal file names containing brackets' do
    Dir.mktmpdir do |dir|
      file = File.join(dir, 'types[1].rb')
      File.write(file, "require 'google/protobuf/duration_pb'")
      assert_nothing_raised do
        create_driver({ class_name: 'google.protobuf.Duration', include_paths: [file] })
      end
    end
  end

  test 'resolves a literal extensionless path containing brackets' do
    Dir.mktmpdir do |dir|
      Dir.mkdir(File.join(dir, 'app[1]'))
      file = File.join(dir, 'app[1]', 'log_pb')
      File.write("#{file}.rb", "require 'google/protobuf/duration_pb'")
      create_driver({ class_name: 'google.protobuf.Duration', include_paths: [file] })
      assert_loaded("#{file}.rb")
    end
  end

  test 'finds a literal file containing brackets on the load path' do
    with_load_path do |dir|
      file = File.join(dir, 'types[1]_pb.rb')
      File.write(file, "require 'google/protobuf/duration_pb'")
      create_driver({ class_name: 'google.protobuf.Duration', include_paths: [File.basename(file)] })
      assert_loaded(file)
    end
  end

  test 'prefers a literal load path entry over a glob match in the working directory' do
    with_load_path do |dir|
      file = File.join(dir, 'events[1]_pb.rb')
      File.write(file, "require 'google/protobuf/duration_pb'")
      Dir.mktmpdir do |cwd|
        Dir.chdir(cwd) do
          File.write('events1_pb.rb', "raise 'unexpected glob match'")
          create_driver({ class_name: 'google.protobuf.Duration', include_paths: [File.basename(file)] })
          assert_loaded(file)
        end
      end
    end
  end

  test 'load prefers a literal file in the working directory over a glob match' do
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.write('types[1]_pb.rb', <<~RUBY)
          require 'google/protobuf/duration_pb'
          File.write('loaded', __FILE__)
        RUBY
        File.write('types1_pb.rb', "raise 'unexpected glob match'")

        create_driver({ class_name: 'google.protobuf.Duration', include_paths: ['types[1]_pb.rb'], require_method: 'load' })
        assert_equal('types[1]_pb.rb', File.basename(File.read('loaded')))
      end
    end
  end

  test 'treats a leading tilde in a glob match as a filename' do
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.write('~a_pb.rb', "require 'google/protobuf/duration_pb'")
        create_driver({ class_name: 'google.protobuf.Duration', include_paths: ['*_pb.rb'] })
        assert_loaded('~a_pb.rb')
      end
    end
  end

  private

  def assert_loaded(file)
    assert($LOADED_FEATURES.any? { |path| File.identical?(path, file) }, "Expected Ruby to load #{file}")
  end

  def with_load_path
    Dir.mktmpdir do |dir|
      $LOAD_PATH.unshift(dir)
      yield dir
    ensure
      $LOAD_PATH.delete(dir)
    end
  end

  def create_driver(conf)
    Fluent::Test::Driver::Formatter.new(Fluent::Plugin::ProtobufFormatter).configure(conf)
  end
end
