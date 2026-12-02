# Пейлоад (ігрові файли)

Ця папка в git **порожня** — і це навмисно.

`payload/` містить файли, які інсталятор копіює в папку гри, із тими самими
відносними шляхами:

```
payload/
├─ payload-manifest.sha256      генерується build_release.py
└─ Data/Win32/...               ігрові файли, НЕ в git
```

## Як заповнити

1. Зібрати актуальне дерево з джерела істини (Google Drive / AgentV8).
2. Покласти його в `build/payload` (не сюди).
3. Перевірити: `python3 tools/verify_pack.py --pack-dir build/payload --strict`.
4. Зібрати реліз: `python3 tools/build_release.py --payload build/payload ...`.

`build/` у `.gitignore`. `build_release.py` сам згенерує
`payload-manifest.sha256` усередині архіву — вручну його створювати не треба.

## Чому не в git

* чужі авторські права (див. `docs/LEGAL.md`);
* розмір (один `ShippingVehicles.sb` — близько 1 ГБ);
* історія git має лишатися читабельною.

Файли, покладені сюди локально, будуть проігноровані git — це нормально.
