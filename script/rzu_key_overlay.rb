# Copyright RZU Informatique

require "gosu"
require "fiddle/import"
require "json"
require "fileutils"
require_relative "input_state"

exit if defined?(Ocra)

module Win
  extend Fiddle::Importer
  dlload "user32.dll", "dwmapi.dll", "kernel32.dll"
  extern "short GetAsyncKeyState(int)"
  extern "void* FindWindowExW(void*, void*, void*, void*)"
  extern "unsigned long GetWindowThreadProcessId(void*, void*)"
  extern "unsigned long GetCurrentProcessId()"
  extern "int SetWindowPos(void*, void*, int, int, int, int, unsigned int)"
  extern "long GetWindowLongW(void*, int)"
  extern "long SetWindowLongW(void*, int, long)"
  extern "int SetLayeredWindowAttributes(void*, unsigned long, unsigned char, unsigned long)"
  extern "int GetSystemMetrics(int)"
  extern "int GetWindowRect(void*, void*)"
  extern "void* LoadImageW(void*, void*, unsigned int, int, int, unsigned int)"
  extern "long long SendMessageW(void*, unsigned int, unsigned long long, long long)"
  extern "long DwmSetWindowAttribute(void*, unsigned int, void*, unsigned int)"
end

class KeyOverlay < Gosu::Window
  WIDTH = 270
  HEIGHT = 348
  DISPLAY_SCALE = 0.65
  VERSION = "0.2.1-dev"
  CONFIG_KEYS = [0x77, 0x78, 0x79, 0x7A, 0x7B].freeze
  TRACKED_KEYS = ([0x01, 0x02, 0x10, 0x11, 0x20, 0x41, 0x44, 0x51, 0x53, 0x57, 0x5A] + CONFIG_KEYS).freeze
  POSITIONS = %w[top_right top_left bottom_right bottom_left].freeze
  PALETTES = [[0xff63d8b5, 0xff102018], [0xff75b7ff, 0xff101b26], [0xffefb78b, 0xff26180f], [0xffc7b1f1, 0xff1a1424], [0xffeaf0f5, 0xff101820]].freeze
  STYLES = %w[solid outline underline].freeze
  LAYOUTS = %w[azerty qwerty].freeze
  SHORTCUTS = { Gosu::KB_F8 => 0x77, Gosu::KB_F9 => 0x78,
                Gosu::KB_F10 => 0x79, Gosu::KB_F11 => 0x7A,
                Gosu::KB_F12 => 0x7B }.freeze

  def initialize(windowed: false)
    @windowed = windowed
    scale = windowed ? 1.0 : DISPLAY_SCALE
    super((WIDTH * scale).round, ((windowed ? HEIGHT : 276) * scale).round, false, 16.666)
    self.caption = "KeyTiles"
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
    @settings_error = false
  rescue SystemCallError
    @settings_error = true
  end

  def update
    configure_window unless @configured
    TRACKED_KEYS.each do |code|
      pressed = if [0x01, 0x02].include?(code)
                  !!@input_state&.pressed?(code)
                else
                  (Win.GetAsyncKeyState(code) & 0x8000) != 0 || !!@input_state&.recent?(code)
                end
      if pressed && !@down[code]
        trigger_shortcut(code) if CONFIG_KEYS.include?(code)
      end
      @down[code] = pressed
    end
  end

  def close
    @input_state&.close
    super
  end

  def button_down(id)
    code = SHORTCUTS[id]
    trigger_shortcut(code) if code
  end

  def trigger_shortcut(code)
    @shortcut_times ||= {}
    now = Gosu.milliseconds
    return if now - @shortcut_times.fetch(code, -1000) < 150
    @shortcut_times[code] = now
    handle_key(code)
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
    when 0x7B
      shift = @down[0x10] || Gosu.button_down?(Gosu::KB_LEFT_SHIFT) || Gosu.button_down?(Gosu::KB_RIGHT_SHIFT)
      control = @down[0x11] || Gosu.button_down?(Gosu::KB_LEFT_CONTROL) || Gosu.button_down?(Gosu::KB_RIGHT_CONTROL)
      close if shift && control
    else
      return
    end
  end

  def configure_window
    title = "KeyTiles\0".encode("UTF-16LE")
    candidate = 0
    loop do
      candidate = Win.FindWindowExW(0, candidate, 0, Fiddle::Pointer[title])
      break unless candidate.to_i.positive?
      owner = [0].pack("L")
      Win.GetWindowThreadProcessId(candidate, Fiddle::Pointer[owner])
      if owner.unpack1("L") == Win.GetCurrentProcessId
        @hwnd = candidate
        break
      end
    end
    return unless @hwnd && @hwnd.to_i.positive?
    dark = [1].pack("l")
    Win.DwmSetWindowAttribute(@hwnd, 20, Fiddle::Pointer[dark], dark.bytesize)
    icon_path = (File.join(__dir__, "images", "app_icon.ico") + "\0").encode("UTF-16LE")
    @icons = [16, 32].map { |size| Win.LoadImageW(0, Fiddle::Pointer[icon_path], 1, size, size, 0x0010) }
    @icons.each_with_index { |icon, index| Win.SendMessageW(@hwnd, 0x0080, index, icon.to_i) if icon.to_i.positive? }
    unless @windowed
      style = Win.GetWindowLongW(@hwnd, -16)
      Win.SetWindowLongW(@hwnd, -16, style & ~0x00cf0000)
      exstyle = Win.GetWindowLongW(@hwnd, -20)
      Win.SetWindowLongW(@hwnd, -20, exstyle | 0x00080000 | 0x00000020 | 0x00000080)
      Win.SetLayeredWindowAttributes(@hwnd, 0, 255, 0x00000001)
    end
    @configured = true
    @input_state = InputState.new(TRACKED_KEYS)
    place_window
  end

  def place_window
    return unless @hwnd
    screen_w = Win.GetSystemMetrics(0)
    screen_h = Win.GetSystemMetrics(1)
    rectangle = [0, 0, 0, 0].pack("l4")
    Win.GetWindowRect(@hwnd, Fiddle::Pointer[rectangle])
    left, top, right, bottom = rectangle.unpack("l4")
    outer_width = right - left
    outer_height = bottom - top
    margin = 24
    x = POSITIONS[@config["position"]].include?("right") ? screen_w - outer_width - margin : margin
    y = POSITIONS[@config["position"]].start_with?("bottom") ? screen_h - outer_height - 64 : margin
    Win.SetWindowPos(@hwnd, -1, x, y, 0, 0, 0x0001 | 0x0010 | 0x0020 | 0x0040)
  end

  def draw
    scale = @windowed ? 1.0 : DISPLAY_SCALE
    Gosu.scale(scale) { draw_content }
  end

  def draw_content
    color, text_color = PALETTES[@config["palette"]]
    Gosu.draw_rect(0, 0, WIDTH, HEIGHT, @windowed ? 0xff101418 : 0xff000000, 0)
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
      foreground = active ? (STYLES[@config["style"]] == "solid" ? text_color : color) : 0xffcbd5df
      draw_tile(x, y, width, height, active ? color : 0xff26313a, foreground, label)
    end
    unless @windowed
      @small.draw_text("Réglages non enregistrés", 12, 0, 5, 0.8, 0.8, 0xffff8282) if @settings_error
      return
    end

    help = "F8 Position · F9 ZQSD/WASD · F10 Color · F11 Style"
    help_scale = [1.0, (WIDTH - 20).fdiv(@small.text_width(help))].min
    help_width = @small.text_width(help) * help_scale
    @small.draw_text(help, (WIDTH - help_width) / 2, 284, 5, help_scale, help_scale, 0xffcbd5df)
    @small.draw_text("KeyTiles · RZU Informatique", 28, 306, 5, 0.9, 0.9, 0xffcbd5df)
    status = @settings_error ? "Réglages non enregistrés" : "#{VERSION} · Ctrl+Maj+F12 Fermer"
    @small.draw_text(status, 20, 326, 5, 0.8, 0.8, 0xffcbd5df)
  end

  def draw_tile(x, y, width, height, color, text_color, label)
    case STYLES[@config["style"]]
    when "outline"
      Gosu.draw_rect(x, y, width, height, color, 2)
      Gosu.draw_rect(x + 2, y + 2, width - 4, height - 4, 0xff101418, 3)
    when "underline"
      Gosu.draw_rect(x, y, width, height, 0xff18232e, 2)
      Gosu.draw_rect(x, y + height - 4, width, 4, color, 3)
    else
      Gosu.draw_rect(x, y, width, height, color, 2)
    end
    scale = [1.0, (width - 14).fdiv(@font.text_width(label))].min
    text_width = @font.text_width(label) * scale
    text_height = @font.height * scale
    @font.draw_text(label, x + (width - text_width) / 2, y + (height - text_height) / 2, 4, scale, scale, text_color)
  end
end

KeyOverlay.new(windowed: ARGV.include?("--windowed")).show if __FILE__ == $PROGRAM_NAME
