# 📱 Sdílení přes QR kód

Posílejte fotky a soubory mezi Macem a telefonem přes Wi-Fi. Bez kabelu, bez AirDropu a bez aplikací.

## Spuštění
Otevřete **Terminál** (Cmd + mezerník → napište „Terminál“), vložte tento řádek a dejte Enter:

```bash
curl -fsSL https://raw.githubusercontent.com/matkoknihkupectvosk-coder/qr-sdileni/main/sdileni.sh | bash
```

Pak naskenujte telefonem QR kód, který se objeví v prohlížeči.

## Co se stane
- Skript zkontroluje, co už máte (Python, knihovnu na QR kódy), a stáhne jen to, co chybí. Nic nepotřebuje heslo.
- Na ploše vznikne složka **„Sdílení QR“**. Co nahrajete z telefonu, objeví se tam, a co do ní dáte, stáhnete do telefonu.
- Funguje jen ve stejné Wi-Fi a každé spuštění má nový tajný kód.
- Když se Mac zeptá na příchozí připojení, klikněte na **Povolit**.
- Ukončení: zavřete okno Terminálu.
