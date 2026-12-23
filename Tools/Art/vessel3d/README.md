# Sprite Vessel dari model 3D

Merender `Assets3D/vessel_rigged_weapons.blend` menjadi `Darkened Path/Art/vessel_*.png` dan `.json`.

```
python3.13 -m venv venv && venv/bin/pip install bpy pillow
for w in greatsword staff scythe daggers; do venv/bin/python render_weapon.py $w; done
venv/bin/python render_menu.py 0; venv/bin/python render_menu.py 1   # frame genap, lalu ganjil
venv/bin/python grade.py          # kontras dan outline supaya cocok dengan musuh
venv/bin/python pack_sheets.py    # hasil di work/game, salin ke Darkened Path/Art
```

- Kamera: `setup()` di `render_setup.py` (yaw 48, pitch 14, menghadap kanan). Pakai nilai yang sama untuk karakter lain.
- Frame saat pukulan mengenai: `IMPACT` di `pack_sheets.py`.
- Kecepatan recovery dan ultimate: `PlayerNode` di `Game/EntityNodes.swift`.
