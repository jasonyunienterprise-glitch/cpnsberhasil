// Review peserta (v3_31): kartu publik, formulir di halaman hasil, dan tiket potongan.
(() => {
  const esc = App.esc, rp = App.rupiah, NILAI = ["", "Kurang", "Cukup", "Baik"], KATA = ["", "Buruk", "Kurang", "Cukup", "Baik", "Sangat baik"];
  const BINTANG = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 2.2c.5 0 .9.3 1.1.7l2.4 4.9 5.4.8c1 .1 1.4 1.4.7 2.1l-3.9 3.8.9 5.4c.2 1-.9 1.8-1.8 1.3L12 18.7l-4.8 2.5c-.9.5-2-.3-1.8-1.3l.9-5.4-3.9-3.8c-.7-.7-.3-2 .7-2.1l5.4-.8 2.4-4.9c.2-.4.6-.7 1.1-.7z"/></svg>';
  const bintang = (n) => `<span class="ul-bintang" role="img" aria-label="${n} dari 5 bintang">${[1, 2, 3, 4, 5].map((i) => `<i${i > n ? ' class="ko"' : ""}>${BINTANG}</i>`).join("")}</span>`;
  const program = (p) => (p === "SKB" ? "SKB Hukum" : "SKD"), tipe = (t) => (t === "MINI" ? "Mini TO" : "Full Try Out");
  const waktu = (t) => new Date(t).toLocaleString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "long", year: "numeric", hour: "2-digit", minute: "2-digit" }) + " WIB";
  const belum = (e) => /PGRST202|could not find the function/i.test(((e && e.message) || "") + " " + ((e && e.code) || ""));

  // Data: { nama, program, tipe, bintang, komentar, terverifikasi }
  const kartu = (x) => `<figure class="ul-kartu ul-${x.program === "SKB" ? "skb" : x.tipe === "MINI" ? "mini" : "full"}">
    <div class="ul-kepala">${bintang(x.bintang)}<span>${program(x.program)} · ${tipe(x.tipe)}</span></div><span class="ul-av" aria-hidden="true">${esc((x.nama || "P")[0].toUpperCase())}</span>
    <blockquote>${esc(x.komentar)}</blockquote><figcaption><b>${esc(x.nama)}</b>${x.terverifikasi ? `<span class="ul-sah">${App.ico("check")}Terverifikasi</span>` : ""}</figcaption></figure>`;
  const tiket = (p, minus) => `<div class="ul-tiket"><b>${minus ? "−" : ""}${rp(p.nominal)}</b><span><strong>Potongan Full Akses</strong>Berlaku sampai ${waktu(p.berakhir)}</span></div>`;

  // ---------- halaman hasil ----------
  async function hasil(o) {
    let st; try { st = await App.rpc("status_ulasan", { p_attempt: o.attempt }); } catch (e) { return; }   // v3_31 belum dijalankan
    if (!st || (!st.boleh && !st.sudah)) return;
    const kotak = o.kotak, skb = o.program === "SKB" ? " ul-skb" : "", hadiah = !st.potongan, nilai = st.hadiah || 20000, sampai = st.hadiah_sampai ? "review sampai " + new Date(new Date(st.hadiah_sampai) - 1).toLocaleDateString("id-ID", { timeZone: "Asia/Jakarta", day: "numeric", month: "long", year: "numeric" }) : "", ingat = "cb_ulasan_" + o.attempt;
    const terkirim = (p) => (kotak.innerHTML = `<section class="ul-ajak${skb}"><div><h2>Terima kasih, review kakak terkirim</h2>${p && p.status === "aktif" ? "<p>Potongannya terpasang sendiri saat memesan Full Akses.</p>" : ""}</div>
      ${p && p.status === "aktif" ? tiket(p) + '<a class="btn btn-amber" href="paket.html">Lihat Full Akses</a>' : ""}</section>`);
    if (st.sudah) return terkirim(st.potongan);
    kotak.innerHTML = `<section class="ul-ajak${skb}"><div><h2>Berapa bintang untuk ${o.tipe === "MINI" ? "Mini TO" : "Try Out"} ini?</h2><p>Kurang dari 1 menit.${hadiah ? ` Dapat potongan ${rp(nilai)} untuk Full Akses${sampai ? ", khusus " + sampai : ""}.` : ""}</p>
      <div class="ul-ketuk" role="group" aria-label="Pilih bintang">${[1, 2, 3, 4, 5].map((i) => `<button type="button" data-n="${i}" aria-label="Beri ${i} bintang">${BINTANG}</button>`).join("")}</div></div>
      <button type="button" class="btn btn-amber" id="ulBagi" aria-haspopup="dialog">Bagikan Pengalaman</button></section>`;
    document.getElementById("ulBagi").onclick = () => buka();
    kotak.querySelectorAll("[data-n]").forEach((b) => (b.onclick = () => buka(+b.dataset.n)));

    function buka(awal) {
      try { localStorage.setItem(ingat, "1"); } catch (e) {}
      if (document.querySelector(".ul-modal")) return;
      const bg = document.createElement("div");
      bg.className = "modal-bg"; bg.setAttribute("role", "dialog"); bg.setAttribute("aria-modal", "true"); bg.setAttribute("aria-labelledby", "ulJudul");
      const baris = (n, l) => `<fieldset class="ul-aspek"><legend>${l}</legend><div class="ul-pil">${[1, 2, 3].map((v) => `<label><input type="radio" name="${n}" value="${v}"><span>${NILAI[v]}</span></label>`).join("")}</div></fieldset>`;
      bg.innerHTML = `<form class="modal ul-modal${skb}" novalidate><div class="ul-atas"><span class="ul-besar" aria-hidden="true">${BINTANG}</span><h2 id="ulJudul">Nilai ${o.tipe === "MINI" ? "Mini TO" : "Try Out"} ini</h2><p>${esc(App.namaTO(o.judul))}</p>
        <button type="button" class="dlg-tutup ul-x" data-ul-tutup aria-label="Tutup">${App.X_SVG}</button>
        <fieldset class="ul-pilih"><legend class="sr-only">Penilaian keseluruhan</legend>${[1, 2, 3, 4, 5].map((i) => `<label><input type="radio" name="bintang" value="${i}" aria-label="${i} bintang, ${KATA[i]}">${BINTANG}</label>`).join("")}</fieldset><b class="ul-kata" aria-hidden="true">Ketuk bintang</b></div>
        <div class="ul-badan">${baris("soal", "Kualitas soal")}${baris("bahas", "Kejelasan pembahasan")}${baris("web", "Kemudahan website")}
        <label class="ul-lbl" for="ulKom">Saran untuk kami <span class="muted">(boleh kosong)</span></label><textarea id="ulKom" rows="2" maxlength="500" placeholder="Apa yang perlu kami perbaiki?"></textarea>
        <fieldset class="ul-izin"><legend>Boleh ditampilkan di halaman depan?</legend><div class="ul-pil"><label><input type="radio" name="izin" value="ya"><span>Ya, boleh</span></label><label><input type="radio" name="izin" value="tidak"><span>Tidak</span></label></div>
        <p class="small muted">Tampil sebagai ${esc(st.nama_publik)}, ${program(o.program)}, ${tipe(o.tipe)}, setelah diperiksa admin.</p></fieldset>
        ${hadiah ? `<div class="ul-tiket"><b>${rp(nilai)}</b><span>Potongan Full Akses, sekali per akun, berlaku 7 hari${sampai ? ". Nominal ini untuk " + sampai : ""}. Didapat apa pun penilaiannya.</span></div>` : ""}
        <p class="ul-galat" role="alert"></p></div>
        <div class="ul-kaki"><button type="button" class="btn btn-ghost" data-ul-tutup>Nanti saja</button><button class="btn btn-primary" type="submit">Kirim Review</button></div></form>`;
      document.body.appendChild(bg);
      const f = bg.querySelector("form"), galat = f.querySelector(".ul-galat");
      const tutup = App.bukaDialog(bg, { pembuka: document.getElementById("ulBagi"), kembali: () => document.getElementById("ulBagi") || kotak.querySelector("a"), saatTutup: () => setTimeout(() => bg.remove(), 0), awal: () => f.querySelector("[name=bintang]:checked") || f.querySelector("[name=bintang]") });
      bg.querySelectorAll("[data-ul-tutup]").forEach((x) => (x.onclick = tutup));
      f.onchange = (e) => {
        galat.textContent = "";
        if (e.target.name !== "bintang") return;
        const n = +e.target.value; f.querySelectorAll(".ul-pilih label").forEach((l, i) => l.classList.toggle("on", i < n)); f.querySelector(".ul-kata").textContent = KATA[n];
      };
      if (awal) { const r = f.querySelector(`[name=bintang][value="${awal}"]`); r.checked = true; r.dispatchEvent(new Event("change", { bubbles: true })); }
      f.onsubmit = async (e) => {
        e.preventDefault();
        const v = (n) => (f.querySelector(`[name=${n}]:checked`) || {}).value;
        const kosong = [["bintang", "bintang"], ["soal", "kualitas soal"], ["bahas", "kejelasan pembahasan"], ["web", "kemudahan website"], ["izin", "izin tampil"]].filter(([n]) => !v(n));
        const salah = (t) => { galat.textContent = t; galat.scrollIntoView({ block: "nearest" }); };
        if (kosong.length) { salah("Belum diisi: " + kosong.map((x) => x[1]).join(", ") + "."); f.querySelector(`[name=${kosong[0][0]}]`).focus(); return; }
        const tb = f.querySelector("[type=submit]"); if (tb.disabled) return; tb.disabled = true; tb.textContent = "Mengirim…";
        try {
          const r = await App.rpc("kirim_ulasan", { p_attempt: o.attempt, p_bintang: +v("bintang"), p_soal: +v("soal"), p_bahas: +v("bahas"), p_web: +v("web"), p_komentar: f.querySelector("#ulKom").value.trim() || null, p_izin: v("izin") === "ya" });
          const p = r.potongan; terkirim(p);
          f.innerHTML = `<div class="ul-atas ul-beres"><span class="ul-besar" aria-hidden="true">${BINTANG}</span><h2 id="ulJudul">Terima kasih, kak!</h2><p>Masukan ini kami pakai untuk memperbaiki soal dan pembahasan.</p></div>
            <div class="ul-badan">${r.potongan_baru ? tiket(p) + '<p class="small muted">Tersimpan di akun dan terpasang sendiri saat memesan Full Akses. Tanpa kode.</p><a class="btn btn-primary" href="paket.html">Lihat Full Akses</a>' : ""}<button type="button" class="btn ${r.potongan_baru ? "btn-ghost" : "btn-primary"}" data-ul-tutup>Kembali ke hasil</button></div>`;
          f.onsubmit = (x) => x.preventDefault(); f.querySelector("[data-ul-tutup]").onclick = tutup; f.querySelector("a,button").focus();
        } catch (err) { salah(App.pesanError(err)); tb.disabled = false; tb.textContent = "Kirim Review"; }
      };
    }
    // Muncul sendiri sekali saja per pengerjaan, dan hanya untuk hasil yang baru keluar.
    let pernah = false; try { pernah = !!localStorage.getItem(ingat); } catch (e) {}
    if (!pernah && !o.diam && Date.now() - new Date(o.selesai) < 864e5) setTimeout(() => { if (!document.body.classList.contains("dialog-buka")) buka(); }, 3000);
  }

  // ---------- beranda ----------
  async function beranda(sek) {
    const grid = sek.querySelector(".ul-grid"), lagi = sek.querySelector(".ul-lagi"); let prog = null, data = [], urut = 0;
    async function muat(tambah) {
      const no = ++urut; lagi.disabled = true;
      let r; try { r = await App.rpc("ulasan_publik", { p_program: prog, p_lewati: tambah ? data.length : 0 }); }
      catch (e) { lagi.disabled = false; if (!sek.classList.contains("hidden")) App.toast(App.pesanError(e)); return; }
      if (no !== urut || !r || !Array.isArray(r.daftar)) return;
      data = tambah ? data.concat(r.daftar) : r.daftar; lagi.disabled = false; lagi.classList.toggle("hidden", data.length >= r.total);
      const nihil = !prog && !r.total; sek.querySelector(".ul-saring").classList.toggle("hidden", nihil); sek.querySelector(".ul-catat").classList.toggle("hidden", nihil);
      grid.classList.toggle("ul-nihil", !data.length);
      grid.innerHTML = data.length ? data.map(kartu).join("") : `<div class="ul-kosong"><span aria-hidden="true">${BINTANG}</span><p>${nihil ? "Belum ada review yang tayang. Kerjakan Try Out, lalu jadi yang pertama bercerita." : "Belum ada review untuk program ini."}</p>${nihil ? '<a class="btn btn-primary" href="#tryout">Lihat Try Out</a>' : ""}</div>`;
      sek.classList.remove("hidden");
    }
    sek.querySelectorAll(".ul-saring button").forEach((b) => (b.onclick = () => { prog = b.dataset.p || null; sek.querySelectorAll(".ul-saring button").forEach((x) => x.setAttribute("aria-pressed", String(x === b))); muat(); }));
    lagi.onclick = () => muat(true); await muat();
  }
  window.Ulasan = { bintang, kartu, tiket, hasil, beranda, belum, program, tipe, waktu, NILAI };
})();
