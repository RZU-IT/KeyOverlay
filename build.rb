require "fileutils"
require "rbconfig"
require "pathname"

root = __dir__
binary_dir = RbConfig::CONFIG.fetch("bindir")
ocra = File.join(binary_dir, "ocra")
abort "Install Ocra first: gem install ocra" unless File.file?(ocra)
output = File.join(root, "dist", "KeyTiles.exe")
FileUtils.mkdir_p(File.dirname(output))
arguments = [RbConfig.ruby, ocra, File.join(root, "script", "rzu_key_overlay.rb"), File.join(root, "script", "images", "app_icon.ico"),
             "--windows", "--add-all-core", "--gem-full=gosu", "--icon",
             File.join(root, "script", "images", "app_icon.ico")]
Dir.glob(File.join(binary_dir, "ruby_builtin_dlls", "*.dll")).sort.each do |library|
  relative = Pathname.new(library).relative_path_from(Pathname.new(binary_dir)).to_s
  arguments.concat(["--dll", relative])
end
runtime = File.join(binary_dir, "libgcc_s_seh-1.dll")
arguments.concat(["--dll", File.basename(runtime)]) if File.file?(runtime)
arguments.concat(["--output", output])
abort "Build failed" unless system(*arguments)
puts output
