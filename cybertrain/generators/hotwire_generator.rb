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

  def generate
    refuse self.class.usage unless args.empty?

    # First: it needs the network, and changes nothing when that fails.
    pin_turbo
    require_streams
    import_turbo
  end

  private

  Importmap = Cybertrain::CLI::Importmap
  Templates = Cybertrain::CLI::Templates
  private_constant :Importmap, :Templates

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

  # Not Base#add_subsystem: that one takes `require "cybertrain"` (or
  # "cybertrain/mysql") for a line that loads every subsystem, and the
  # streams are not the framework's.
  def require_streams
    line = "require \"#{STREAMS}\""
    ["bin/#{Cybertrain::CLI::Build.app_name(root)}.rb", "bin/db.rb"].each do |path|
      source = read(path)
      next if source.nil?

      lines = source.split("\n", -1)
      if lines.any? { |one| Cybertrain::Gen::Dialect.required_spec(one.strip) == STREAMS }
        puts "identical #{path} (#{line})"
        next
      end
      at = Templates.commented_require(lines, STREAMS)
      lines[at] = lines[at].delete_prefix("# ") unless at < 0
      write(path, at < 0 ? Templates.insert_require(lines, line) : lines.join("\n"), line)
    end
  end

  def import_turbo
    source = read(SCRIPT)
    if source.nil?
      puts "#{SCRIPT} not found: add #{IMPORT} to the module your pages load"
    elsif source.match?(%r{^(?!\s*(?://|\*)).*\b(?:import|from)\b.*["']#{TURBO}["']})
      puts "identical #{SCRIPT} (#{IMPORT})"
    else
      write(SCRIPT, with_import(source), IMPORT)
    end
  end

  # The commented line `cybertrain new` writes, uncommented; without one, the
  # line before the first import, or at the top.
  def with_import(source)
    uncommented = source.sub(%r{^//[ \t]*#{IMPORT}(?=;?[ \t]*$)}, IMPORT)
    return uncommented unless uncommented == source

    at = source.index(/^import\b/) || 0
    "#{source[0, at]}#{IMPORT}\n#{source[at..]}"
  end

  # nil when there is no such file.
  def read(path)
    full = File.join(root, path)
    File.read(full, encoding: "UTF-8") if File.file?(full)
  end

  def write(path, text, added)
    File.write(File.join(root, path), text)
    puts "insert #{path} (#{added})"
  end
end
