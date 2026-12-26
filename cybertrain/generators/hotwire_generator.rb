# `cybertrain generate hotwire`: turns Turbo Streams on in an application that
# depends on this package. The command finds it there and runs it under Ruby:
# no program compiles it. It edits
#
#   config/importmap.rb             the pin of @hotwired/turbo
#   bin/NAME.rb, bin/db.rb          require "cybertrain/streams"
#   app/javascript/application.js   import "@hotwired/turbo"
#
# and leaves what is there already as it is, so run again it changes nothing.
require "cybertrain/cli/generator_base"

class Cybertrain::Generators::HotwireGenerator < Cybertrain::Generators::Base
  usage "usage: cybertrain generate hotwire"

  TURBO = "@hotwired/turbo"
  STREAMS = "cybertrain/streams"
  SCRIPT = "app/javascript/application.js"
  IMPORT = "import \"#{TURBO}\""

  # A comment or a string of JavaScript. Regular expressions are not
  # recognised: one that holds a quote, a backtick, // or /* is read as the
  # start of one of these. An import hidden that way is written a second time,
  # which is harmless; in a file with such a regular expression and template
  # literals the new line can land in a literal, so look at the diff.
  COMMENT_OR_STRING = %r{//[^\n]*|/\*.*?(?:\*/|\z)|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`}m
  # The line `cybertrain new` writes.
  COMMENTED = %r{\A//[ \t]*#{IMPORT};?\s*\z}

  def generate
    refuse self.class.usage unless args.empty?

    # First: it needs the network, and changes nothing when that fails.
    pin_turbo
    require_streams
    import_turbo
  end

  private

  Importmap = Cybertrain::CLI::Importmap
  private_constant :Importmap

  # As `cybertrain importmap pin @hotwired/turbo` does it; a pin the
  # application has stays, whatever its release.
  def pin_turbo
    pins = read(Importmap::PATH)
    if !pins.nil? && pins.lines.any? { |line| Importmap.pins?(line.strip, TURBO) }
      puts "identical #{Importmap::PATH} (#{TURBO})"
    else
      Importmap.run(root, ["pin", TURBO])
    end
  end

  def require_streams
    add_subsystem(STREAMS)
    path = "bin/#{Cybertrain::CLI::Build.app_name(root)}.rb"
    puts "#{path} not found: add require \"#{STREAMS}\" to the program" if read(path).nil?
  end

  def import_turbo
    source = read(SCRIPT)
    if source.nil?
      puts "#{SCRIPT} not found: add #{IMPORT} to the module your pages load"
    elsif code_of(source).match?(/\b(?:import|from)\s*\(?\s*["']#{TURBO}["']/)
      puts "identical #{SCRIPT} (#{IMPORT})"
    else
      File.write(File.join(root, SCRIPT), with_import(source))
      puts "insert #{SCRIPT} (#{IMPORT})"
    end
  end

  # The commented line uncommented; without one, the line before the first
  # import, or at the top.
  def with_import(source)
    source.scan(COMMENT_OR_STRING) do |token|
      at = $~.begin(0)
      next unless token.match?(COMMENTED) && (at.zero? || source[at - 1] == "\n")

      return source[0, at] + token.sub(%r{\A//[ \t]*}, "") + source[(at + token.size)..]
    end
    at = code_of(source).index(/^import\b(?!\s*[(.])/) || 0
    "#{source[0, at]}#{IMPORT}\n#{source[at..]}"
  end

  # The script with its comments and its strings, but for the name of Turbo,
  # blank: every other character is where it was.
  def code_of(source)
    source.gsub(COMMENT_OR_STRING) { |token| token[1..-2] == TURBO ? token : token.gsub(/[^\n]/, " ") }
  end

  # nil when there is no such file.
  def read(path)
    full = File.join(root, path)
    File.read(full, encoding: "UTF-8") if File.file?(full)
  end
end
