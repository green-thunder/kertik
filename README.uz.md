<p align="center">
  <img src="docs/hero.png" width="900" alt="Ekran tepasida ochilgan Kertik: piksel soat, ob-havo, qo'shiq, ishlar ro'yxati va tonggi vodiyda yurgan qoplon bolasi">
</p>

<h1 align="center">Kertik</h1>

<p align="center">
  <b>Mac kertigidagi kichkina qorli vodiy.</b><br>
  Claude limitlari, musiqa, fayllar, to'qqizta kichik vosita va yettita o'yin bir qarashda. Mac'ingizda notch yo'qmi? Kertik o'zi chizib beradi.
</p>

<p align="center">
  <a href="#ornatish">O'rnatish</a> ·
  <a href="#ichida-nima-bor">Ichida nima bor</a> ·
  <a href="#maxfiylik">Maxfiylik</a> ·
  <a href="#bilib-qoying">Bilib qo'ying</a> ·
  <a href="README.md">English</a>
</p>

---

<img src="docs/closed.png" alt="Yopiq notch: qoplon bolasi, keyingi namozgacha qolgan vaqt, Claude'ning 5 soatlik va haftalik limiti, protsessor, xotira va diskdagi bo'sh joy">

Yopiq turganda menyu qatorining o'rtasida eng kerakli raqamlarni ko'rsatadi. Ustiga borsangiz ochiladi, ketsangiz yopiladi. Qoplon bolasi yuradi, musiqaga raqsga tushadi, Claude limiti tugaganda esa uxlab qoladi.

<h2 id="ornatish">O'rnatish</h2>

macOS 14 yoki yangisi va Apple'ning Command Line Tools to'plami kerak (`xcode-select --install`). Xcode shart emas.

```bash
git clone https://github.com/green-thunder/kertik.git && cd kertik
```

```bash
./build.sh && ./install.sh
```

Dastur shu Mac uchun yig'iladi, tekshiriladi, `~/Applications` ga qo'yiladi va Mac yonganda o'zi ochiladi. O'chirish uchun avval Kertik sozlamalarida (tishli g'ildirak) Quit Kertik'ni bosing, keyin:

```bash
launchctl bootout gui/$(id -u)/app.kertik.Kertik; rm -rf ~/Applications/Kertik.app ~/Library/LaunchAgents/app.kertik.Kertik.plist
```

<h2 id="ichida-nima-bor">Ichida nima bor</h2>

### Hamma Claude limiti, bir bosishda almashtirish

<img src="docs/limits.png" alt="Claude bo'limi: ishlatilayotgan hisob 5 soatlik limitining 92 foizida, yonida yana uchta hisob, limitlari, yangilanish vaqti va Switch tugmasi">

Hamma Claude Code hisobingizning 5 soatlik va haftalik sarfi, yangilanishiga qancha qolgani va aniq soati. Halqadagi oq belgi bir tekis sarfni bildiradi: undan o'tgan bo'lsangiz, limit vaqtidan oldin tugaydi. **Switch** hisobni almashtiradi, **Auto-switch** esa buni siz qo'ygan tartibda o'zi qiladi.

Bu bo'limga [ccs](https://github.com/green-thunder/claude-code-account-switcher) kerak, hisoblarni o'sha saqlaydi. U bo'lmasa, Kertik bu bo'limni ko'rsatmaydi.

### Musiqa, qaysi pleyerda bo'lsa ham

<img src="docs/music.png" alt="Musiqa bo'limi: muqova, qo'shiq nomi, vaqt chizig'i, aralashtirish, takrorlash va yoqtirish tugmalari, Mac ovozi">

Mac nima chalayotgan bo'lsa, o'sha: dasturda ham, brauzerda ham. Aralashtirish, takrorlash va yoqtirish tugmalari pleyerda bor bo'lsa chiqadi. Tugmalar yopiq notchda ham turadi, <kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd> bilan <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> esa istalgan dasturdan oldingi qo'shiqqa o'tkazadi, to'xtatadi va keyingisiga o'tkazadi. Spotify dasturi yo'qmi? Kertik'ning Spotify oynasida hisobingizga bir marta kirasiz. Keyin notchdagi <b>Play Spotify</b> oxirgi qo'shiqni oyna ham, brauzer ham ochmasdan davom ettiradi. Notchda video yoki boshqa pleyer turganda ham shu tugma bor: avval uni to'xtatadi.

### To'qqizta kichik vosita

<img src="docs/tools.png" alt="Vositalar bo'limi: namoz vaqtlari, valyuta, jahon vaqti, kalkulyator, rang, sanoq, telesuflyor, kompyuter holati va ekran vaqti">

Har bir katakning o'zida ma'lumot bor: keyingi namozgacha qolgan vaqt, bugungi dollar kursi, qolgan kunlar. Bittasini ochsangiz, qolganlari tepadagi qatorda bir bosishda turadi.

<img src="docs/prayer.png" alt="Namoz vaqtlari: quyosh yo'li ostidagi masjid, pastda olti vaqt va keyingi namozgacha qolgan vaqt">

| World clock | Countdown |
|---|---|
| <img src="docs/world.png" alt="Oltita shahar, har biri o'z osmoni ostida, pastda kun chizg'ichi va ustida yurayotgan qoplon bolasi"> | <img src="docs/countdown.png" alt="Yangi yilgacha qolgan kunlar, bayroqcha tomon yurayotgan qoplon bolasi va yana uchta kutilayotgan kun"> |

- **Prayer times:** keyingi namozgacha qancha qolgani, shu yerda ham, yopiq notchda ham. Shaharni, o'nta hisoblash usulidan birini va Asr qanday hisoblanishini tanlaysiz. Osmon o'sha joydagi haqiqiy quyoshga ergashadi.
- **Currency:** yettitagacha valyuta yonma-yon, O'zbekiston Markaziy banki kursi bo'yicha.
- **World clock:** har bir shahar o'z osmoni ostida. Kunni surib, hamma uyg'oq bo'ladigan soatni topasiz.
- **Calculator:** ifodani to'liq yozasiz, oxirgi hisoblar saqlanib turadi.
- **Color:** ekrandagi istalgan rangni oling, HEX, RGB yoki HSL ko'rinishida nusxalang.
- **Countdown:** kutayotgan kuningizga necha kun qolgani. Kalendarda kun ustiga borsangiz, unga necha kun borligi ko'rinadi.
- **Teleprompter:** nutqingiz kamera tagida o'zingiz tanlagan tezlikda yuradi.
- **Stats:** protsessor, grafika, xotira, disk, tarmoq, batareya va quloqchin zaryadi.
- **Screen time:** kuningiz qaysi dasturlarga ketgani.

### Touch Bar, agar Mac'ingizda bo'lsa

<img src="docs/touch-bar.png" alt="Uchta Touch Bar qatori: hisoblar va limit tomon yurayotgan qoplon bolasi, tugmalar, auto-switch sozlamasi">

Control Strip'dagi kichik tugma doim 5 soatlik sarfni ko'rsatadi. Bossangiz hisoblar, almashtirish, auto-switch va pleyer chiqadi. Qoplon bolasi bayroqcha tomon yuradi, bayroqcha esa limitingiz.

### Dam olish

<img src="docs/break.png" alt="Dam olish bo'limi: qoplon bolasining to'qligi, kayfiyati va kuchi, yonida yettita o'yin va nafas mashqi">

Qoplon bolasi och qoladi, zerikadi, charchaydi. Ovqat bering, kalava otib o'ynang, dam oldiring. Ovqatni o'yinlar va oxirigacha yetkazilgan pomodoro bilan topasiz.

| 2048 | Breathe |
|---|---|
| <img src="docs/2048.png" alt="Notch ichida 2048 o'yini"> | <img src="docs/breathe.png" alt="Nafas mashqi: kattalashib kichrayadigan doira va sanoq"> |

Snow run, Fish catch, 2048, Blocks, Minesweeper, Typing va Darts, yoki uch xil nafas mashqidan biri bilan bir daqiqa tinchlanish. 2048, Blocks va Minesweeper'da notchni o'rtada yopsangiz, o'yin sizni kutib turadi.

### Mayda, lekin foydali

- **Home:** piksel soat, ob-havo, qo'shiq va uchta ishlar ro'yxati.
- **Shelf:** faylni notchga tashlab qo'ying, keyin sudrab oling, ulashing yoki AirDrop orqali yuboring.
- **Clipboard:** oxirgi 50 ta nusxalangan matn, qidiruvi bilan. Har kuni kerak bo'ladiganini qadab qo'ying.
- **Timer:** taymer, fokus va tanaffus vaqti o'zingizga moslanadigan pomodoro va sekundomer. Vaqt tugaguncha qoplon bolasi yuguradi.
- **O'zingizga moslang:** bo'limlar tepada, pastda yoki chapda, istagan tartibda va faqat keraklilari.
- **Vaqtga qarab o'zgaradigan vodiy:** tong, kun, shom va tun soatingizga ergashadi.
- **O'rdak:** har bir tugma bosilganda g'aqillashi mumkin. Karnay tugmasidan pasaytirasiz yoki o'chirasiz.

<h2 id="maxfiylik">Maxfiylik</h2>

- Ro'yxatdan o'tish ham, kuzatuv ham, bizning server ham yo'q.
- Nusxalangan matn faqat xotirada turadi. Faqat qadaganingiz shu Mac'da saqlanadi. Parol dasturlari maxfiy deb belgilagani olinmaydi.
- Ekran vaqtini Kertik o'zi sanaydi, u shu Mac'da qoladi.
- O'rdak tugma necha marta bosilganini sanaydi, qaysi tugmaligini o'qimaydi.
- Claude hisoblari `ccs` bilan Keychain'da turadi, Kertik ularga tegmaydi.
- Pleyer muqova bermasa, Kertik uni Apple'ning iTunes qidiruvidan so'raydi. Faqat qo'shiq va ijrochi nomi yuboriladi.
- Ob-havo Open-Meteo'dan olinadi, unga siz tanlagan shahar nomi va joylashuvi ketadi (boshida bu vaqt mintaqangiz nomidagi shahar). Kurslar cbu.uz'dan olinadi, unga hech narsa ketmaydi. Ikkisi ham faqat siz qarab turganda so'raladi.
- Namoz vaqtlari shu Mac'ning o'zida hisoblanadi, shahar ob-havoniki bilan bitta.

<h2 id="bilib-qoying">Bilib qo'ying</h2>

- **Yengil:** yopiq turganda bitta protsessor yadrosining 1% ga yaqini va 40 MB xotira (2018-yilgi MacBook Pro'da o'lchangan).
- **Reduce Motion** yoqilgan bo'lsa, qor va qoplon bolasi qimirlamaydi.
- **Buyruqlar:** `~/Applications/Kertik.app/Contents/MacOS/Kertik --status` raqamlar va qo'shiqni JSON ko'rinishida beradi, `--player previous|toggle|next` musiqani boshqaradi.
- **Ruxsatlar:** kerak emas. Kertik kamera, mikrofon, ekranni yozib olish yoki Accessibility uchun ruxsat so'ramaydi.
- **Yopiq macOS chaqiruvlari:** pleyer va Touch Bar uchun macOS'da ochiq yo'l yo'q. Keyingi macOS bu ikkisini buzishi mumkin.
- **Bitta Intel Mac'da** (macOS 15, haqiqiy notch yo'q) sinalgan. Apple silicon va haqiqiy notch uchun ham yozilgan, lekin ularda sinamaganman. Biror narsa noto'g'ri bo'lsa, [yozing](https://github.com/green-thunder/kertik/issues).

## Rahmat

Ob-havo ma'lumoti: [Open-Meteo.com](https://open-meteo.com/) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). Kurslar: [O'zbekiston Markaziy banki](https://cbu.uz/).

Halqalar g'oyasi Hamed Elfayome'ning [Claude-Usage-Tracker](https://github.com/hamed-elfayome/Claude-Usage-Tracker) loyihasidan. Kertik Anthropic, Apple yoki Spotify bilan bog'liq emas.

[MIT](LICENSE)
