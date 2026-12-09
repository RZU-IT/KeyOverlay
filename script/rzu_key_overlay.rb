# Copyright RZU Informatique

require "gosu"
require "fiddle/import"
require "json"
require "fileutils"

exit if defined?(Ocra)

module Win
  extend Fiddle::Importer
  dlload "user32.dll"
  extern "short GetAsyncKeyState(int)"
  extern "void* FindWindowW(void*, void*)"
  extern "int SetWindowPos(void*, void*, int, int, int, int, unsigned int)"
  extern "long GetWindowLongW(void*, int)"
  extern "long SetWindowLongW(void*, int, long)"
  extern "int SetLayeredWindowAttributes(void*, unsigned long, unsigned char, unsigned long)"
  extern "int GetSystemMetrics(int)"
end

class KeyOverlay < Gosu::Window
  WIDTH = 270
  HEIGHT = 348
  CONFIG_KEYS = [0x77, 0x78, 0x79, 0x7A, 0x1B].freeze
  POSITIONS = %w[top_right top_left bottom_right bottom_left].freeze
  PALETTES = [[0xff20c997, 0xffeafff8], [0xffef4444, 0xffffeeee], [0xff3b82f6, 0xffeff6ff], [0xfff59e0b, 0xfffffbeb], [0xffa855f7, 0xfffaf5ff]].freeze
  STYLES = %w[solid outline glow].freeze
  LAYOUTS = %w[azerty qwerty].freeze

  def initialize
    super(WIDTH, HEIGHT, false, 16.666)
    self.caption = "RZU Key Overlay"
    @font = Gosu::Font.new(26, name: "Segoe UI Semibold")
    @small = Gosu::Font.new(14, name: "Segoe UI Semibold")
    @down = {}
    @config_path = File.join(ENV.fetch("LOCALAPPDATA", Dir.home), "RZU", "KeyOverlay", "config.json")
    @config = load_config
    @configured = false
  end

  def load_config
    defaults = { "position" => 0, "layout" => 0, "palette" => 0, "style" => 0 }
    return defaults unless File.file?(@config_path)
    saved = JSON.parse(File.read(@config_path, encoding: "UTF-8"))
    return defaults unless saved.is_a?(Hash)
    limits = { "position" => POSITIONS.length, "layout" => LAYOUTS.length,
               "palette" => PALETTES.length, "style" => STYLES.length }
    defaults.each_key do |key|
      value = saved[key]
      defaults[key] = value if value.is_a?(Integer) && value.between?(0, limits[key] - 1)
    end
    defaults
  rescue JSON::ParserError, SystemCallError
    defaults
  end

  def save_config
    FileUtils.mkdir_p(File.dirname(@config_path))
    File.write(@config_path, JSON.pretty_generate(@config), mode: "w", encoding: "UTF-8")
    place_window
  end

  def update
    configure_window unless @configured
    (1..254).each do |code|
      pressed = (Win.GetAsyncKeyState(code) & 0x8000) != 0
      if pressed && !@down[code]
        handle_key(code)
      end
      @down[code] = pressed
    end
  end

  def handle_key(code)
    case code
    when 0x77
      @config["position"] = (@config["position"] + 1) % POSITIONS.length
      save_config
    when 0x78
      @config["layout"] = (@config["layout"] + 1) % LAYOUTS.length
      save_config
    when 0x79
      @config["palette"] = (@config["palette"] + 1) % PALETTES.length
      save_config
    when 0x7A
      @config["style"] = (@config["style"] + 1) % STYLES.length
      save_config
    when 0x1B
      close
    else
      return
    end
  end

  def configure_window
    title = "RZU Key Overlay\0".encode("UTF-16LE")
    @hwnd = Win.FindWindowW(0, Fiddle::Pointer[title])
    return unless @hwnd.to_i.positive?
    exstyle = Win.GetWindowLongW(@hwnd, -20)
    Win.SetWindowLongW(@hwnd, -20, exstyle | 0x00080000 | 0x00000020 | 0x00000080)
    Win.SetLayeredWindowAttributes(@hwnd, 0, 245, 0x00000002)
    @configured = true
    place_window
  end

  def place_window
    return unless @hwnd
    screen_w = Win.GetSystemMetrics(0)
    screen_h = Win.GetSystemMetrics(1)
    margin = 24
    x = POSITIONS[@config["position"]].include?("right") ? screen_w - WIDTH - margin : margin
    y = POSITIONS[@config["position"]].start_with?("bottom") ? screen_h - HEIGHT - 64 : margin
    Win.SetWindowPos(@hwnd, -1, x, y, WIDTH, HEIGHT, 0x0010 | 0x0040)
  end

  def draw
    color, text_color = PALETTES[@config["palette"]]
    Gosu.draw_rect(0, 0, WIDTH, HEIGHT, 0xff101418, 0)
    movement = @config["layout"].zero? ? %w[Z Q S D] : %w[W A S D]
    tiles = [
      [movement[0], movement[0].ord, 103, 14, 64, 64],
      [movement[1], movement[1].ord, 31, 86, 64, 64],
      [movement[2], movement[2].ord, 103, 86, 64, 64],
      [movement[3], movement[3].ord, 175, 86, 64, 64],
      ["LMB", 0x01, 31, 158, 100, 54],
      ["RMB", 0x02, 139, 158, 100, 54],
      ["SPACE", 0x20, 31, 220, 208, 48]
    ]
    tiles.each do |label, code, x, y, width, height|
      active = @down[code]
      draw_tile(x, y, width, height, active ? color : 0xff26313a,
                active ? text_color : 0xffcbd5df, label)
    end
    help = "F8 Position · F9 ZQSD/WASD · F10 Color · F11 Style"
    help_scale = [1.0, (WIDTH - 20).fdiv(@small.text_width(help))].min
    help_width = @small.text_width(help) * help_scale
    @small.draw_text(help, (WIDTH - help_width) / 2, 284, 5, help_scale, help_scale, 0xffcbd5df)
    @small.draw_text("KeyOverlay · by RZU Informatique", 18, 306, 5, 0.9, 0.9, 0xffcbd5df)
    @small.draw_text("Esc Close", 106, 326, 5, 0.8, 0.8, 0xffcbd5df)
  end

  def draw_tile(x, y, width, height, color, text_color, label)
    case STYLES[@config["style"]]
    when "outline"
      Gosu.draw_rect(x, y, width, height, color, 2)
      Gosu.draw_rect(x + 2, y + 2, width - 4, height - 4, 0xff101418, 3)
    when "glow"
      Gosu.draw_rect(x, y, width, height, color, 2)
      Gosu.draw_rect(x, y, width, 3, color, 3)
      Gosu.draw_rect(x, y + height - 3, width, 3, color, 3)
    else
      Gosu.draw_rect(x, y, width, height, color, 2)
    end
    scale = [1.0, (width - 14).fdiv(@font.text_width(label))].min
    text_width = @font.text_width(label) * scale
    text_height = @font.height * scale
    @font.draw_text(label, x + (width - text_width) / 2, y + (height - text_height) / 2, 4, scale, scale, text_color)
  end
end

KeyOverlay.new.show if __FILE__ == $PROGRAM_NAME
