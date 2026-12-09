require "fiddle/import"

module NativeInput
  extend Fiddle::Importer
  dlload "user32.dll"
  extern "void* SetWindowsHookExW(int, void*, void*, unsigned long)"
  extern "int UnhookWindowsHookEx(void*)"
  extern "long long CallNextHookEx(void*, int, unsigned long long, long long)"
end

class InputState
  MINIMUM_HIGHLIGHT_MS = 100

  def initialize(keys)
    @keys = keys
    @presses = {}
    @held = {}
    @callbacks = []
    @handles = []
    install(13) do |message, data|
      if [0x100, 0x104].include?(message)
        code = Fiddle::Pointer.new(data)[0, 4].unpack1("L")
        code = 0x10 if [0xa0, 0xa1].include?(code)
        code = 0x11 if [0xa2, 0xa3].include?(code)
        remember(code)
      end
    end
    install(14) do |message, _data|
      mouse_event(message)
    end
  end

  def self.now
    Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000
  end

  def remember(code)
    @presses[code] = InputState.now if @keys.include?(code)
  end

  def recent?(code)
    last = @presses[code]
    last && InputState.now - last < MINIMUM_HIGHLIGHT_MS
  end

  def mouse_event(message)
    event = {0x201 => [0x01, true], 0x202 => [0x01, false],
             0x204 => [0x02, true], 0x205 => [0x02, false]}[message]
    return unless event
    code, down = event
    @held[code] = down
    remember(code) if down
  end

  def pressed?(code)
    @held[code] || !!recent?(code)
  end

  def installed?
    @handles.length == 2 && @handles.all? { |handle| handle.to_i.positive? }
  end

  def close
    @handles.each { |handle| NativeInput.UnhookWindowsHookEx(handle) if handle.to_i.positive? }
    @handles.clear
  end

  private

  def install(kind, &observe)
    callback = Fiddle::Closure::BlockCaller.new(Fiddle::TYPE_INTPTR_T,
      [Fiddle::TYPE_INT, Fiddle::TYPE_INTPTR_T, Fiddle::TYPE_INTPTR_T]) do |code, message, data|
      observe.call(message, data) if code.zero?
      NativeInput.CallNextHookEx(0, code, message, data)
    end
    @callbacks << callback
    @handles << NativeInput.SetWindowsHookExW(kind, callback, 0, 0)
  end
end
