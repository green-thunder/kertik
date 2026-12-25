<p align="center">
  <img src="docs/hero.png" width="900" alt="Ekran tepasida ochilgan Kertik: piksel soat, qo'shiq, ishlar ro'yxati va tonggi vodiyda yurgan qoplon bolasi">
</p>

<h1 align="center">Kertik</h1>

<p align="center">
  <b>Mac kertigidagi kichkina qorli vodiy.</b><br>
  Claude limitlari, musiqa, fayllar, taymer va kichik o'yin bir qarashda. Mac'ingizda notch yo'qmi? Kertik o'zi chizib beradi.
</p>

<p align="center">
  <a href="#ornatish">O'rnatish</a> ·
  <a href="#ichida-nima-bor">Ichida nima bor</a> ·
  <a href="#maxfiylik">Maxfiylik</a> ·
  <a href="#bilib-qoying">Bilib qo'ying</a> ·
  <a href="README.md">English</a>
</p>

---

<img src="docs/closed.png" alt="Yopiq notch: qoplon bolasi, Claude'ning 5 soatlik va haftalik limiti, protsessor, xotira va diskdagi bo'sh joy">

Yopiq turganda menyu qatorining o'rtasida eng kerakli raqamlarni ko'rsatadi. Ustiga borsangiz ochiladi, ketsangiz yopiladi. Qoplon bolasi yuradi, musiqaga raqsga tushadi, Claude limiti tugaganda esa uxlab qoladi.

<h2 id="ornatish">O'rnatish</h2>

macOS 14 yoki yangisi va Apple'ning Command Line Tools to'plami kerak (`xcode-select --install`). Xcode shart emas.

```bash
git clone https://github.com/green-thunder/kertik.git && cd kertik
```

```bash
./build.sh && ./install.sh
```

Dastur shu Mac uchun yig'iladi, tekshiriladi, `~/Applications` ga qo'yiladi va Mac yonganda o'zi ochiladi. O'chirish uchun avval notch ichidan Kertik'ni yoping, keyin:

```bash
launchctl bootout gui/$(id -u)/app.kertik.Kertik; rm -rf ~/Applications/Kertik.app ~/Library/LaunchAgents/app.kertik.Kertik.plist
```

<h2 id="ichida-nima-bor">Ichida nima bor</h2>

### Hamma Claude limiti, bir bosishda almashtirish

<img src="docs/limits.png" alt="Claude bo'limi: ishlatilayotgan hisob 5 soatlik limitining 92 foizida, yonida yana uchta hisob, limitlari, yangilanish vaqti va Switch tugmasi">

Hamma Claude Code hisobingizning 5 soatlik va haftalik sarfi, yangilanishiga qancha qolgani va aniq soati. Halqadagi oq belgi bir tekis sarfni bildiradi: undan o'tgan bo'lsangiz, limit vaqtidan oldin tugaydi. **Switch** hisobni almashtiradi, **Auto-switch** esa buni siz qo'ygan tartibda o'zi qiladi.

Bu bo'limga [ccs](https://github.com/green-thunder/claude-code-account-switcher) kerak, hisoblarni o'sha saqlaydi. U bo'lmasa, Kertik bu bo'limni ko'rsatmaydi.

### Musiqa, qaysi pleyerda bo'lsa ham

<img src="docs/music.png" alt="Musiqa bo'limi: muqova, qo'shiq nomi, vaqt chizig'i va pleyer tugmalari">

Mac nima chalayotgan bo'lsa, o'sha: dasturda ham, brauzerda ham. Tugmalar yopiq notchda ham turadi, <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd> bilan <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> esa istalgan dasturdan oldingi qo'shiqqa o'tkazadi, to'xtatadi va keyingisiga o'tkazadi. Spotify dasturi yo'qmi? Kertik'ning Spotify oynasida hisobingizga bir marta kirasiz. Keyin notchdagi <b>Play Spotify</b> oxirgi qo'shiqni oyna ham, brauzer ham ochmasdan davom ettiradi.

### Touch Bar, agar Mac'ingizda bo'lsa

<img src="docs/touch-bar.png" alt="Uchta Touch Bar qatori: hisoblar va limit tomon yurayotgan qoplon bolasi, tugmalar, auto-switch sozlamasi">

Control Strip'dagi kichik tugma doim 5 soatlik sarfni ko'rsatadi. Bossangiz hisoblar, almashtirish, auto-switch va pleyer chiqadi. Qoplon bolasi bayroqcha tomon yuradi, bayroqcha esa limitingiz.

### Dam olish

| Snow run | Breathe |
|---|---|
| <img src="docs/snow-run.png" alt="Qoplon bolasi archadan sakrayapti"> | <img src="docs/breathe.png" alt="Nafas mashqi: kattalashib kichrayadigan doira va sanoq"> |

Archalardan sakrang, baliq tuting yoki uch xil nafas mashqidan biri bilan bir daqiqa tinchlaning.

### Mayda, lekin foydali

- **Home:** piksel soat, qo'shiq va ishlar ro'yxati.
- **Shelf:** faylni notchga tashlab qo'ying, kerak bo'lganda sudrab oling.
- **Clipboard:** oxirgi 50 ta nusxalangan matn.
- **Timer:** vaqt tugaguncha qoplon bolasi yuguradi.
- **Vaqtga qarab o'zgaradigan vodiy:** tong, kun, shom va tun soatingizga ergashadi.
- **O'rdak:** har bir tugma bosilganda g'aqillashi mumkin. Karnay tugmasidan pasaytirasiz yoki o'chirasiz.

<h2 id="maxfiylik">Maxfiylik</h2>

- Ro'yxatdan o'tish ham, kuzatuv ham, bizning server ham yo'q.
- Nusxalangan matn faqat xotirada turadi, parol dasturlari maxfiy deb belgilagani olinmaydi.
- O'rdak tugma necha marta bosilganini sanaydi, qaysi tugmaligini o'qimaydi.
- Claude hisoblari `ccs` bilan Keychain'da turadi, Kertik ularga tegmaydi.
- Pleyer muqova bermasa, Kertik uni Apple'ning iTunes qidiruvidan so'raydi. Faqat qo'shiq va ijrochi nomi yuboriladi.

<h2 id="bilib-qoying">Bilib qo'ying</h2>

- **Yengil:** yopiq turganda bitta protsessor yadrosining 1% ga yaqini va 40 MB xotira (2018-yilgi MacBook Pro'da o'lchangan).
- **Reduce Motion** yoqilgan bo'lsa, qor va qoplon bolasi qimirlamaydi.
- **Buyruqlar:** `~/Applications/Kertik.app/Contents/MacOS/Kertik --status` raqamlar va qo'shiqni JSON ko'rinishida beradi, `--player previous|toggle|next` musiqani boshqaradi.
- **Yopiq macOS chaqiruvlari:** pleyer va Touch Bar uchun macOS'da ochiq yo'l yo'q. Keyingi macOS bu ikkisini buzishi mumkin.
- **Bitta Intel Mac'da** (macOS 15, haqiqiy notch yo'q) sinalgan. Apple silicon va haqiqiy notch uchun ham yozilgan, lekin ularda sinamaganman. Biror narsa noto'g'ri bo'lsa, [yozing](https://github.com/green-thunder/kertik/issues).

## Rahmat

Halqalar g'oyasi Hamed Elfayome'ning [Claude-Usage-Tracker](https://github.com/hamed-elfayome/Claude-Usage-Tracker) loyihasidan. Kertik Anthropic, Apple yoki Spotify bilan bog'liq emas.

[MIT](LICENSE)
