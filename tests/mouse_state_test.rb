require 'minitest/autorun'
require_relative '../script/rzu_key_overlay'

class MouseStateTest < Minitest::Test
  def setup
    @input = InputState.new([1, 2])
    @time = 1000.0
    @clock = InputState.method(:now)
    InputState.define_singleton_method(:now) { @test_clock }
    InputState.instance_variable_set(:@test_clock, @time)
  end

  def teardown
    InputState.define_singleton_method(:now, @clock)
    @input.close
  end

  def advance
    @time += InputState::MINIMUM_HIGHLIGHT_MS + 1
    InputState.instance_variable_set(:@test_clock, @time)
  end

  def test_left_click_does_not_activate_right
    @input.mouse_event(0x201)
    assert @input.pressed?(1)
    refute @input.pressed?(2)
    advance
    assert @input.pressed?(1)
    @input.mouse_event(0x202)
    refute @input.pressed?(1)
  end

  def test_right_click_does_not_activate_left
    @input.mouse_event(0x204)
    assert @input.pressed?(2)
    refute @input.pressed?(1)
    advance
    assert @input.pressed?(2)
    @input.mouse_event(0x205)
    refute @input.pressed?(2)
  end

  def test_brief_click_remains_visible_then_expires
    @input.mouse_event(0x201)
    @input.mouse_event(0x202)
    assert @input.pressed?(1)
    refute @input.pressed?(2)
    advance
    refute @input.pressed?(1)
  end

  def test_simultaneous_buttons_release_independently
    @input.mouse_event(0x201)
    @input.mouse_event(0x204)
    advance
    @input.mouse_event(0x202)
    refute @input.pressed?(1)
    assert @input.pressed?(2)
    @input.mouse_event(0x205)
    refute @input.pressed?(2)
  end

  def test_mouse_move_does_not_activate_buttons
    @input.mouse_event(0x200)
    refute @input.pressed?(1)
    refute @input.pressed?(2)
  end

  def test_overlay_does_not_mix_physical_mouse_polling_with_hook_events
    overlay = KeyOverlay.allocate
    overlay.instance_variable_set(:@configured, true)
    overlay.instance_variable_set(:@down, {})
    overlay.instance_variable_set(:@input_state, @input)
    polling = Win.method(:GetAsyncKeyState)
    Win.define_singleton_method(:GetAsyncKeyState) do |code|
      raise 'Mouse must have a single input source' if [1, 2].include?(code)
      0
    end
    @input.mouse_event(0x201)
    overlay.update
    assert overlay.instance_variable_get(:@down)[1]
    refute overlay.instance_variable_get(:@down)[2]
  ensure
    Win.define_singleton_method(:GetAsyncKeyState, polling) if polling
  end
end
