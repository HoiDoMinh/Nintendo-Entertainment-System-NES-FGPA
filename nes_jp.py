import serial
from pynput import keyboard
import sys

# CAU HINH CONG COM
COM_PORT = 'COM3' 
BAUD_RATE = 115200

try:
    ser = serial.Serial(COM_PORT, BAUD_RATE, timeout=0)
    print(f"Connected to {COM_PORT}")
except:
    print(f"Error: Could not open {COM_PORT}. Check connection!")
    sys.exit()

# JOYPAD 1: WASD + JKUI
jp1_map = {
    'w': (b'w', b'W'), 's': (b's', b'S'), 'a': (b'a', b'A'), 'd': (b'd', b'D'),
    'j': (b'j', b'J'), 'k': (b'k', b'K'), 'u': (b'u', b'U'), 'i': (b'i', b'I')
}

# JOYPAD 2: Arrows + Numpad 1, 2, 3, 4
jp2_map = {
    keyboard.Key.up:    (b'\x01', b'\x11'),
    keyboard.Key.down:  (b'\x02', b'\x12'),
    keyboard.Key.left:  (b'\x03', b'\x13'),
    keyboard.Key.right: (b'\x04', b'\x14'),
    keyboard.KeyCode.from_vk(97):  (b'\x31', b'\x21'),
    keyboard.KeyCode.from_vk(98):  (b'\x32', b'\x22'),
    keyboard.KeyCode.from_vk(99):  (b'\x33', b'\x23'),
    keyboard.KeyCode.from_vk(100): (b'\x34', b'\x24')
}

pressed_keys = set()

def get_key_id(key):
    if hasattr(key, 'vk') and key.vk is not None:
        if 97 <= key.vk <= 100 or key in [keyboard.Key.up, keyboard.Key.down, keyboard.Key.left, keyboard.Key.right]:
            return keyboard.KeyCode.from_vk(key.vk) if hasattr(key, 'vk') else key
    if hasattr(key, 'char') and key.char is not None:
        return key.char
    return key

def on_press(key):
    try:
        k = get_key_id(key)
        if k in jp1_map and k not in pressed_keys:
            ser.write(jp1_map[k][0])
            pressed_keys.add(k)
        elif k in jp2_map and k not in pressed_keys:
            ser.write(jp2_map[k][0])
            pressed_keys.add(k)
    except:
        pass

def on_release(key):
    try:
        k = get_key_id(key)
        if k in jp1_map and k in pressed_keys:
            ser.write(jp1_map[k][1])
            pressed_keys.remove(k)
        elif k in jp2_map and k in pressed_keys:
            ser.write(jp2_map[k][1])
            pressed_keys.remove(k)
        if key == keyboard.Key.esc:
            return False
    except:
        pass

print("--- NES DUAL CONTROLLER (NUMPAD MODE) ---")
print("JP1: WASD (Move), J/K (A/B), U/I (Sel/Start)")
print("JP2: ARROWS (Move), 1/2 (A/B), 3/4 (Sel/Start)")
print("Press ESC to exit.")

with keyboard.Listener(on_press=on_press, on_release=on_release) as listener:
    listener.join()
