// Usulan rumpun/topik SKB Hukum, deskripsi, dan instruksi paket. Dihitung di browser admin, tanpa layanan luar.
// Urutan bukti: topik yang ditulis admin > dasar hukum dan istilah di soal > kategori soal.
// Hasil hanya usulan: yang buktinya lemah atau bertentangan ditandai "perlu_dicek".
(function () {
  "use strict";
  const rapi = (t) => String(t || "").toLowerCase().replace(/[’‘`]/g, "'").replace(/\s+/g, " ").trim();

  // ---------- kategori soal → rumpun ----------
  const KATEGORI = [
    [/acara pidana/, "acara-pidana"], [/acara perdata/, "acara-perdata"], [/formil peradilan agama|^peradilan agama$/, "peradilan/agama"],
    [/materiil peradilan agama|perkawinan/, "islam/perkawinan"], [/ekonomi syariah/, "islam/ekonomi"], [/jinayat/, "islam/jinayat"], [/hisab|rukyat|falak/, "islam/falak"], [/kitab/, "islam/bahasa-arab"], [/hukum islam/, "islam"],
    [/militer/, "peradilan/militer"], [/peradilan tata usaha|tata usaha negara|ptun/, "peradilan/tun"], [/kejaksaan|etika profesi|kelembagaan hukum/, "peradilan/profesi"],
    [/pajak/, "peradilan/khusus"], [/kehakiman|kelembagaan peradilan|peradilan/, "peradilan"], [/administrasi negara|tata pemerintahan/, "han"],
    [/korupsi|pidana khusus/, "pidana/khusus"], [/kriminologi/, "pidana/kriminologi"], [/pidana/, "pidana"], [/perlindungan anak/, "sektoral/anak"], [/agraria|pertanahan/, "sektoral/agraria"],
    [/kekayaan intelektual/, "sektoral/ki"], [/dagang|bisnis|perusahaan/, "sektoral/bisnis"], [/ketenagakerjaan|perburuhan/, "sektoral/ketenagakerjaan"], [/internasional/, "sektoral/internasional"],
    [/perdata/, "perdata"], [/tata negara/, "htn"], [/norma/, "pengantar/norma"], [/sistem hukum indonesia|pengantar hukum indonesia|hukum adat/, "pengantar/phi"], [/pengantar ilmu/, "pengantar/pih"],
  ];
  const AGAMA = /peradilan agama|perkawinan|syariah|islam/;

  // ---------- topik tulisan admin → rumpun/topik ----------
  // fungsi menerima kategori (huruf kecil). Hasil null = topik terlalu umum, lanjut ke kategori dan isi soal
  const TOPIK = [
    // topik gabungan: rumpunnya dipilih dari isi soal, hanya di antara dua bidang itu
    [/pidana & acara pidana/, () => ["pidana", "acara-pidana"]], [/tata negara & kekuasaan/, () => ["htn", "peradilan"]], [/administrasi negara & ptun/, () => ["han", "peradilan"]], [/islam & peradilan agama/, () => ["islam", "peradilan"]],
    [/lembaga negara dan peradilan/, (k) => (/pidana|kriminologi/.test(k) ? null : ["htn", "peradilan"])], [/penyelesaian sengketa perbankan/, "peradilan/agama"], [/^hukum lingkungan/, () => "sektoral/lingkungan"],
    // topik terlalu umum: ikuti kategori soalnya, kecuali kategorinya memang pengantar
    [/konsep dasar hukum|sejarah hukum|struktur dan interaksi|^asas hukum acara$/, (k, t) => (/pengantar|sistem hukum|norma/.test(k) && !/acara/.test(t) ? (/sejarah/.test(t) ? "pengantar/phi" : "pengantar/pih") : null)],
    [/putusan pengadilan|^kasasi|permohonan kasasi|musyawarah (hakim|majelis)|putusan (lepas|provisi)/, (k, t) => (/acara pidana/.test(k) ? (/kasasi/.test(t) ? "acara-pidana/upaya-hukum" : "acara-pidana/pemeriksaan") : /acara perdata/.test(k) ? "acara-perdata/putusan" : null)],
    [/kuhp nasional/, "pidana/kuhp"], [/oportunitas/, "acara-pidana"],
    [/militer|oditur/, "peradilan/militer"],
    [/sistem peradilan pidana anak/, "acara-pidana/anak"], [/perlindungan anak/, "sektoral/anak"],
    [/tppu|pencucian uang|ppatk|pihak pelapor|kpk|korupsi|gratifikasi|suap|pengambilalihan perkara|kewenangan penindakan|hadiah terkait/, "pidana/khusus"],
    [/kompetensi ekonomi syariah/, "peradilan/agama"], [/syariah|wakaf|nazhir|zakat|akad |musyarakah|mudharabah/, "islam/ekonomi"],
    [/jarimah|jinay|uqubat/, "islam/jinayat"], [/sharaf|nahwu/, "islam/bahasa-arab"], [/hijriah|hilal|waktu salat|kiblat|gerhana|selisih tanggal|awal bulan|bujur/, "islam/falak"],
    [/fikih|ijtihad|wad'i/, "islam/fikih"],
    [/^cerai (talak|gugat)$|upaya hukum cerai|kompetensi (relatif )?cerai|sidang perceraian|gugatan perceraian|penetapan setelah ikrar|akta cerai|kepala putusan|(kewenangan|kompetensi) (pengadilan|peradilan) agama|sengketa hak milik/, "peradilan/agama"],
    [/^perceraian$/, (k) => (/formil/.test(k) ? "peradilan/agama" : "islam/perkawinan")],
    [/waris|wasiat|hibah/, (k) => (/^hukum perdata|sistem hukum/.test(k) ? "perdata/orang" : "islam/waris")],
    [/perkawinan dan keluarga/, (k) => (AGAMA.test(k) ? "islam/perkawinan" : "perdata/orang")],
    [/alasan perceraian|akibat perceraian|talak|idd?ah|isbat|poligami|hadanah|khuluk|li'an|nasab|wali nikah|kawin hamil|hakam|perkawinan|pemeliharaan (anak|keluarga)|nafkah|perwalian|harta bersama|pengangkatan anak/, "islam/perkawinan"],
    [/lambang mahkamah agung|ikahi|panca brata|seloka|lambang|kejaksaan|jaksa\b|organisasi profesi hakim/, "peradilan/profesi"],
    [/kompetensi hubungan industrial|putusan hubungan industrial/, "peradilan/khusus"], [/bipartit|perselisihan/, "sektoral/ketenagakerjaan"],
    [/pengadilan pajak|kedudukan pengadilan ham/, "peradilan/khusus"], [/hukum pajak/, "sektoral/pajak"],
    [/hakim agung|mkh|kepaniteraan ma|mahkamah agung|pimpinan ma|kedudukan ma$/, "peradilan/ma"],
    [/mahkamah konstitusi|hakim konstitusi|komisi yudisial/, "peradilan/mk-ky"], [/peradilan umum/, "peradilan/umum"],
    [/ptun|ktun|sengketa tun|gugatan tun|objek sengketa tun|dismissal|kewajiban tergugat|pemeriksaan persiapan|peradilan tata usaha/, "peradilan/tun"],
    [/persidangan elektronik|administrasi (perkara|peradilan)|jabatan fungsional/, "peradilan/administrasi"],
    [/kekuasaan kehakiman|lingkungan peradilan|pengawasan peradilan|persidangan terbuka|pengucapan putusan|penghinaan terhadap pengadilan|praduga tak bersalah/, "peradilan/asas"],
    [/aupb|umum pemerintahan yang baik/, "han/aupb"],
    [/administrasi pemerintahan|aparatur sipil|pemerintahan daerah|pelayanan publik|pengawasan pemerintahan|diskresi|kewenangan pemerintahan|sumber kewenangan|konsesi|dispensasi|perizinan|atribusi|delegasi|keputusan (terikat|administrasi)|perubahan keputusan|definisi tata usaha|hukum administrasi|sengketa kewenangan|fungsi pemerintahan/, "han/pemerintahan"],
    [/keputusan tata usaha negara/, (k) => (/peradilan/.test(k) ? "peradilan/tun" : "han/pemerintahan")],
    [/integritas dan antikorupsi|antikorupsi/, "pidana/khusus"],
    [/kriminologi|viktimologi|kontrol sosial|pelabelan|teori (konflik|belajar)|kejahatan ekonomi/, "pidana/kriminologi"],
    [/praperadilan/, "acara-pidana/praperadilan"], [/penahanan/, "acara-pidana/penahanan"],
    [/penyelidikan|penyidik|penangkapan|penggeledahan|^penyitaan$|barang sitaan|tersangka/, "acara-pidana/penyidikan"],
    [/dakwaan|pembuktian (pidana|saksi)|pemeriksaan (cepat|pidana)|saksi meringankan|berkas perkara|kompetensi pengadilan pidana|koneksitas|teori pembuktian|asas pembuktian pidana/, "acara-pidana/pemeriksaan"],
    [/upaya hukum luar biasa|banding pidana|kembali pidana|putusan pidana|rehabilitasi|^grasi/, "acara-pidana/upaya-hukum"], [/restoratif|pemasyarakatan/, (k) => (/acara/.test(k) ? "acara-pidana" : "pidana/pemidanaan")],
    [/pertanggungjawaban|percobaan|persiapan tindak|penyertaan|pembantuan|perbarengan|pengulangan|penghapus pidana|alasan pembenar|kealpaan|delik/, "pidana/pertanggungjawaban"],
    [/asas (legalitas|nasional aktif|teritorial|universal|pelindungan)|ruang lingkup hukum pidana|hukum pidana|aturan pidana|tempat tindak pidana|yurisdiksi pidana|hukum yang hidup/, "pidana/asas"],
    [/pemidanaan|sanksi pidana|kedaluwarsa/, "pidana/pemidanaan"], [/tindak pidana|pidana korporasi|makar/, "pidana"],
    [/jaminan|hipotek/, (k) => (/acara/.test(k) ? "acara-perdata/putusan" : "perdata/jaminan")],
    [/perikatan|perjanjian internasional/, (k, t) => (/internasional/.test(t) ? "sektoral/internasional" : "perdata/perikatan")],
    [/perjanjian|wanprestasi|perbuatan melawan hukum|cacat kehendak/, (k) => (/^hukum pidana/.test(k) ? "pidana" : "perdata/perikatan")],
    [/subjek hukum dan domisili|pengampuan|kecakapan perdata/, "perdata/orang"], [/kebendaan|hak absolut/, "perdata/benda"], [/sistematika kuhperdata/, "perdata"],
    [/mediasi|perdamaian/, "acara-perdata/mediasi"],
    [/pembuktian perdata|beban pembuktian|sumpah pelengkap/, "acara-perdata/pembuktian"],
    [/eksekusi perdata|upaya hukum perdata|verzet|verstek|sita |penyitaan perdata|perlawanan|putusan (sela|serta)|amar putusan|alasan kasasi/, "acara-perdata/putusan"],
    [/gugatan|posita|rekonvensi|intervensi|eksepsi|kompetensi (pengadilan|relatif) perdata|pemanggilan|ketidakhadiran|kewenangan|hukum acara perdata/, (k, t) => (/perdata/.test(k + t) ? "acara-perdata/gugatan" : null)],
    [/hak milik|hak guna|hak atas tanah|uupa|pertanahan|akta tanah|pendaftaran tanah|fungsi sosial tanah/, "sektoral/agraria"],
    [/kekayaan intelektual|konvensi (paris|internasional ki)|merek|cipta(an)?\b|hak terkait|ekspresi budaya/, "sektoral/ki"], [/badan usaha|firma|perbankan dan persaingan|perlindungan konsumen|restrukturisasi/, "sektoral/bisnis"],
    [/internasional|diplomatik|konflik yurisdiksi/, "sektoral/internasional"],
    [/hak asasi|kewarganegaraan|hak untuk hidup|komnas ham/, "htn/ham"],
    [/hukum tata negara|konvensi ketatanegaraan|presiden|uud|undang-undang dasar|kedaulatan|negara (kesatuan|hukum)|partai politik|apbn|pembagian kekuasaan|pembatasan kekuasaan|otonomi|pemilu|pemilihan umum|dpd|keuangan negara|sistem pemerintahan|kekuasaan pemerintahan|penguasaan negara|wilayah negara|organisasi kemasyarakatan/, "htn/konstitusi"],
    [/sumber hukum|perundang-undangan|pembentukan (undang|peraturan)|pengganti undang|pengujian peraturan|konflik norma|keberlakuan/, "pengantar/sumber"],
    [/norma|kesadaran hukum|asas hukum umum|penegakan/, "pengantar/norma"],
    [/hukum adat|sistem hukum|pluralisme|sejarah hukum/, "pengantar/phi"],
    [/istilah hukum|pengantar ilmu|subjek hukum|objek hukum|peristiwa hukum|hukum (positif|alam|formil|materiil)|formil dan materiil|tujuan hukum|fungsi hukum|keadilan|dicita-citakan/, "pengantar/pih"],
  ];

  // ---------- teks soal: dasar hukum (5) dan istilah khas (2–3) ----------
  const TEKS = [
    ["peradilan/agama", 5, /uu(\s+no\.?| nomor)?\s*(7 tahun 1989|3 tahun 2006|50 tahun 2009)|undang-undang peradilan agama|mahkamah syar'?iyah/],
    ["peradilan/agama", 3, /pengadilan agama|cerai (talak|gugat)|ikrar talak/],
    ["peradilan/tun", 5, /(5 tahun 1986|9 tahun 2004|51 tahun 2009)|peradilan tata usaha negara|\bptun\b|keputusan tata usaha negara|\bktun\b/], ["peradilan/tun", 3, /dismissal|pemeriksaan persiapan|fiktif (positif|negatif)|sengketa tata usaha/],
    ["peradilan/militer", 5, /31 tahun 1997|pengadilan militer|peradilan militer|oditur|\bankum\b|prajurit|hakim militer|tata usaha militer/],
    ["peradilan/ma", 5, /14 tahun 1985|undang-undang mahkamah agung|hakim agung|ketua muda mahkamah|majelis kehormatan hakim/], ["peradilan/ma", 2, /mahkamah agung/],
    ["peradilan/mk-ky", 5, /24 tahun 2003|22 tahun 2004|hakim konstitusi|komisi yudisial/], ["peradilan/mk-ky", 3, /mahkamah konstitusi/],
    ["peradilan/umum", 5, /2 tahun 1986|8 tahun 2004|49 tahun 2009|undang-undang peradilan umum|hakim pengadilan tinggi|ketua pengadilan negeri diangkat/], ["peradilan/umum", 2, /peradilan umum/],
    ["peradilan/asas", 5, /48 tahun 2009|undang-undang kekuasaan kehakiman/], ["peradilan/asas", 3, /kekuasaan kehakiman|badan peradilan/],
    ["peradilan/khusus", 5, /14 tahun 2002|pengadilan pajak|pengadilan hubungan industrial|pengadilan niaga|pengadilan ham/],
    ["peradilan/administrasi", 5, /e-?court|e-?litigasi|persidangan (secara )?elektronik|7 tahun 2022|register perkara|panitera muda|juru sita|jurusita/], ["peradilan/administrasi", 2, /panitera|kepaniteraan/],
    ["peradilan/profesi", 5, /kejaksaan|jaksa agung|\bikahi\b|panca brata|adhyaksa|kode etik hakim|jenjang jabatan jaksa|lambang (mahkamah|kejaksaan|hakim)/],
    ["acara-pidana/anak", 5, /11 tahun 2012|\bsppa\b|diversi|peradilan pidana anak|anak yang berhadapan|anak yang berkonflik/],
    ["acara-pidana/praperadilan", 5, /praperadilan/], ["acara-pidana/penahanan", 5, /penahanan|perintah penahanan/], ["acara-pidana/penyidikan", 4, /penyidik|penyelidik|penangkapan|penggeledahan|tertangkap tangan|tersangka|\bbap\b/],
    ["acara-pidana/pemeriksaan", 4, /surat dakwaan|penuntut umum|terdakwa|acara pemeriksaan (cepat|singkat|biasa)/], ["acara-pidana", 5, /\bkuhap\b|hukum acara pidana|8 tahun 1981|20 tahun 2025/],
    ["acara-pidana/upaya-hukum", 3, /terpidana|banding .*pidana|putusan pidana/],
    ["pidana/khusus", 5, /korupsi|gratifikasi|pencucian uang|\btppu\b|\bppatk\b|\bkpk\b|31 tahun 1999|20 tahun 2001|8 tahun 2010|terorisme|narkotika/],
    ["pidana/kriminologi", 5, /kriminolog|viktimolog|lombroso|sutherland|differential association|labell?ing|anomie|kontrol sosial/],
    ["pidana/pertanggungjawaban", 4, /percobaan|penyertaan|pembantuan|overmacht|noodweer|daya paksa|pembelaan terpaksa|dolus|culpa|residiv|concursus|perbarengan|alasan (pembenar|pemaaf|penghapus)|pertanggungjawaban pidana/],
    ["pidana/pemidanaan", 4, /pidana (pokok|tambahan|mati|penjara|denda|pengawasan|kerja sosial)|pemidanaan|tujuan pidana/], ["pidana/asas", 4, /asas legalitas|nullum|asas (teritorial|nasional (aktif|pasif)|universal|personal)|hukum pidana/],
    ["pidana/kuhp", 4, /1 tahun 2023|kuhp (nasional|baru)/], ["pidana", 3, /\bkuhp\b|tindak pidana|pencurian|pembunuhan|penipuan|penggelapan|delik/],
    ["perdata/perikatan", 4, /wanprestasi|perikatan|perjanjian|1320|1338|1365|melawan hukum|onrechtmatige|somasi|overeenkomst|ingkar janji/], ["perdata/jaminan", 5, /hak tanggungan|fidusia|hipotek|gadai|borgtocht|penanggungan utang|jaminan (kebendaan|perorangan)/],
    ["perdata/orang", 3, /pengampuan|curat|ahli waris|pewaris|legitime|perwalian|domisili|perkawinan/], ["perdata/benda", 4, /bezit|hak kebendaan|benda (bergerak|tidak bergerak|tetap)|servituut|erfpacht/], ["perdata", 3, /kuh ?perdata|burgerlijk|\bbw\b/],
    ["acara-perdata", 5, /\bhir\b|\brbg\b|\brv\b|hukum acara perdata/], ["acara-perdata/gugatan", 4, /penggugat|tergugat|surat gugatan|posita|petitum|rekonvensi|eksepsi|intervensi|tussenkomst|voeging|vrijwaring|class action|gugatan/],
    ["acara-perdata/pembuktian", 4, /akta (otentik|autentik|di bawah tangan)|alat bukti .*(perdata)|sumpah (pemutus|pelengkap|penambah|suppletoir|decisoir)|beban pembuktian|pengakuan di (muka|depan)/], ["acara-perdata/mediasi", 5, /mediasi|mediator|1 tahun 2016|akta perdamaian/],
    ["acara-perdata/putusan", 4, /verstek|verzet|conservatoir|revindicatoir|revindikasi|sita (jaminan|eksekusi)|eksekusi|derden|uitvoerbaar|serta-merta/],
    ["islam/perkawinan", 4, /talak|iddah|khulu|hadanah|nikah|mahar|li'an|1 tahun 1974|16 tahun 2019|poligami|rujuk/], ["islam/waris", 5, /ashabah|dzaw|zawil|wasiat wajibah|kewarisan islam|hibah.*khi/], ["islam", 4, /kompilasi hukum islam|\bkhi\b|al-?qur|hadis|syariat/],
    ["islam/ekonomi", 5, /syariah|wakaf|nazhir|zakat|murabahah|mudharabah|musyarakah|ijarah|\bakad\b(?! nikah)/], ["islam/jinayat", 5, /jinayat|jarimah|hudud|qishash|diyat|ta'?zir|qanun|uqubat/], ["islam/fikih", 5, /ushul|fikih|fiqh|ijtihad|qiyas|istihsan|maslahah|mukallaf/],
    ["islam/bahasa-arab", 2, /[\u0600-\u06ff]{2}/], ["islam/bahasa-arab", 6, /nahwu|sharaf|i'rab|fi'il|isim|wazan/], ["islam/falak", 5, /hilal|rukyat|hisab|kiblat|gerhana|hijriah|bujur/],
    ["han/aupb", 5, /asas-asas umum pemerintahan|asas umum pemerintahan|\baupb\b|\baaupb\b|good governance|detournement/], ["han/pemerintahan", 5, /30 tahun 2014|administrasi pemerintahan|diskresi|freies ermessen|atribusi|delegasi|dispensasi|konsesi|hukum administrasi/],
    ["han/pemerintahan", 4, /20 tahun 2023|aparatur sipil|\basn\b|23 tahun 2014|pemerintahan daerah|25 tahun 2009|pelayanan publik/],
    ["htn/ham", 4, /hak asasi manusia|39 tahun 1999|26 tahun 2000|kewarganegaraan|komnas/], ["htn/konstitusi", 4, /\bmpr\b|\bdpr\b|\bdpd\b|\bbpk\b|konstitusi\b(?! dan komisi)|impeachment|presidensial|parlementer|kedaulatan|amandemen|trias politica/], ["htn/konstitusi", 2, /uud|presiden|undang-undang dasar/],
    ["sektoral/agraria", 5, /5 tahun 1960|\buupa\b|hak guna|agraria|hak atas tanah|hak ulayat|\bppat\b|sertifikat tanah/], ["sektoral/anak", 5, /35 tahun 2014|23 tahun 2002|perlindungan anak|\bkpai\b/], ["sektoral/ki", 5, /hak cipta|\bmerek\b|\bpaten\b|kekayaan intelektual/],
    ["sektoral/bisnis", 5, /perseroan|\bfirma\b|\bcv\b|kepailitan|\bpkpu\b|persaingan usaha|\bkppu\b|perlindungan konsumen|kuhd/], ["sektoral/ketenagakerjaan", 5, /ketenagakerjaan|bipartit|tripartit|pekerja\/buruh|serikat pekerja|13 tahun 2003|2 tahun 2004/], ["sektoral/internasional", 5, /hukum internasional|diplomatik|konsuler|\bpbb\b|konvensi wina|traktat|ekstradisi/],
    ["pengantar/sumber", 4, /12 tahun 2011|hierarki peraturan|lex (superior|specialis|posterior)|sumber hukum|yurisprudensi|doktrin|undang-undang tidak berlaku surut/],
    ["pengantar/norma", 4, /norma (kesopanan|kesusilaan|agama|hukum)|kaidah (sosial|hukum)|kesadaran hukum/], ["pengantar/phi", 4, /hukum adat|van vollenhoven|sistem hukum (nasional|indonesia|eropa|anglo)|civil law|common law|asas konkordansi/],
    ["pengantar/pih", 4, /aliran (hukum|legisme|positivis)|hukum positif|ius constit|hans kelsen|stufen|tujuan hukum|subjek hukum|objek hukum|recht?svacuum|penafsiran|analogi|a contrario|definisi hukum|hukum objektif/],
  ];

  const rumpunDari = (id) => (id || "").split("/")[0];
  function dariTopik(topik, kat) {
    for (const [re, h] of TOPIK) if (re.test(topik)) return typeof h === "function" ? h(kat, topik) : h;
    return null;
  }
  // skor per rumpun = jumlah bukti semua topiknya; topik terpilih = topik terkuat di rumpun itu
  function nilaiTeks(q) {
    const utama = rapi([q.soal, q.jawab].join(" ")), dukung = rapi(q.pembahasan).slice(0, 1500), n = {};
    for (const [id, w, re] of TEKS) { const v = re.test(utama) ? w : re.test(dukung) ? w * 0.6 : 0; if (v) n[id] = (n[id] || 0) + v; }
    const r = {}; Object.entries(n).forEach(([id, v]) => { const k = rumpunDari(id), x = (r[k] = r[k] || { v: 0, t: k, m: 0 }); x.v += v; if (id !== k && v > x.m) { x.m = v; x.t = id; } });
    return Object.entries(r).map(([k, x]) => ({ r: k, ...x })).sort((a, b) => b.v - a.v);
  }
  // q: { subtes, topik, soal, jawab, pembahasan } → { t, s: "otomatis" | "perlu_dicek" } ; t null = tidak ada bukti
  function tebak(q) {
    const kat = rapi(q.subtes), top = rapi(q.topik);
    if (/manajerial|sosio|^(twk|tiu|tkp)$/.test(kat)) return { t: null, s: null, sebab: "bukan" };
    const kk = (KATEGORI.find(([re]) => re.test(kat)) || [])[1] || null, tt = top ? dariTopik(top, kat) : null, teks = nilaiTeks(q), a = teks[0], b = teks[1];
    if (Array.isArray(tt)) {
      const c = teks.filter((x) => tt.includes(x.r));
      return c.length ? { t: c[0].t, s: c[0].v >= 4 && c[0].v - (c[1] ? c[1].v : 0) >= 2 ? "otomatis" : "perlu_dicek" } : { t: tt[0], s: "perlu_dicek" };
    }
    if (tt) {
      // topik admin hanya menyebut rumpun: teks boleh memperinci topiknya
      if (!tt.includes("/")) { const x = teks.find((y) => y.r === tt); return { t: x && x.m >= 4 ? x.t : tt, s: "otomatis" }; }
      return { t: tt, s: "otomatis" };
    }
    if (kk) {
      const x = teks.find((y) => y.r === rumpunDari(kk));
      if (kk.includes("/")) return { t: kk, s: a && a.r !== rumpunDari(kk) && a.v >= 8 && !x ? "perlu_dicek" : "otomatis" };
      if (x) return { t: x.t, s: a.r === x.r || a.v - x.v < 5 ? "otomatis" : "perlu_dicek" };
      return { t: kk, s: a && a.v >= 5 ? "perlu_dicek" : "otomatis" };
    }
    if (!a) return { t: null, s: null, sebab: "kosong" };
    return { t: a.t, s: a.v >= 5 && a.v - (b ? b.v : 0) >= 3 ? "otomatis" : "perlu_dicek" };
  }

  // Penjelasan untuk admin: bukti, alternatif, keyakinan, dan alasan ditinjau. Isi soal, jawaban benar, dan pembahasan yang menentukan;
  // pilihan pengecoh tidak pernah dibaca. Topik di berkas yang bertentangan dengan isi soal tidak lagi lolos otomatis.
  const VERSI = "2026-12-29.1";
  function jelaskan(q) {
    // soal "kecuali/bukan": jawaban benarnya justru hal di luar topik, jadi tidak ikut dinilai
    const lawan = /\bkecuali\b|\bbukan (termasuk|merupakan)\b|\btidak termasuk\b/i.test(q.soal || ""), x = lawan ? { ...q, jawab: "" } : q;
    const h = tebak(x), utama = rapi([x.soal, x.jawab].join(" ")), dukung = rapi(q.pembahasan).slice(0, 1500), teks = nilaiTeks(x);
    if (h.sebab === "bukan") return { ...h, bukti: [], alternatif: [], keyakinan: "", alasan: "", versi: VERSI };
    let t = h.t, s = h.s, alasan = "";
    const r0 = rumpunDari(t), milik = teks.find((y) => y.r === r0), kuat = teks[0];
    if (t && kuat && kuat.r !== r0 && kuat.v >= 5 && !milik) { alasan = "Topik di berkas berbeda dengan isi soal"; t = kuat.t; s = "perlu_dicek"; }
    else if (t && kuat && kuat.r !== r0 && kuat.v >= 5 && kuat.v - (milik ? milik.v : 0) >= 5) { alasan = "Isi soal lebih dekat ke bidang lain"; s = "perlu_dicek"; }
    else if (!t) alasan = "Tidak ada istilah yang dikenali";
    else if (s === "perlu_dicek") alasan = teks.length > 1 && teks[0].v - teks[1].v < 3 ? "Istilah dari dua bidang sama kuat" : "Bukti di isi soal masih sedikit";
    const gbr = !!q.gambar || /\b(gambar|tabel|grafik|diagram)\b/i.test(q.soal || "");
    if (gbr && !milik) { alasan = "Bergantung pada gambar"; s = t ? "perlu_dicek" : s; }
    const bukti = [], r = rumpunDari(t);
    for (const [id, w, re] of TEKS) { if (rumpunDari(id) !== r) continue; const a = re.exec(utama), b = a ? null : re.exec(dukung); if (a || b) bukti.push({ kata: (a || b)[0].slice(0, 60), dari: a ? "soal" : "pembahasan", w }); }
    bukti.sort((a, b) => (a.dari !== "soal") - (b.dari !== "soal") || b.w - a.w);
    if (!bukti.length && t && (q.topik || q.subtes)) bukti.push({ kata: String(q.topik || q.subtes).slice(0, 60), dari: q.topik ? "kolom topik" : "kolom kategori", w: 1 });
    const v = (teks.find((y) => y.r === r) || { v: 0 }).v;
    return { ...h, t, s, bukti: bukti.slice(0, 3), alternatif: teks.filter((y) => y.r !== r).slice(0, 2).map((y) => y.t), keyakinan: !t ? "" : s === "perlu_dicek" ? "Rendah" : v >= 5 ? "Tinggi" : "Sedang", alasan, versi: VERSI };
  }

  // l: hasil tebak tiap soal → usulan kelompok paket. 70% sebagai batas "satu bidang".
  // Judul didahulukan bila bidangnya memang yang terbanyak di paket itu (mis. "PIH 1" yang menyinggung banyak bidang).
  function paket(l, judul) {
    const ada = l.filter((x) => x && x.t); if (!ada.length || ada.length < l.length * 0.5) return { t: null, s: null };
    const top = (f) => { const n = {}; ada.forEach((x) => { const k = f(x.t); n[k] = (n[k] || 0) + 1; }); return Object.entries(n).sort((a, b) => b[1] - a[1])[0]; };
    const r = top(rumpunDari), t = top((x) => x), ragu = l.filter((x) => !x || !x.t || x.s === "perlu_dicek").length > l.length * 0.3;
    const jd = judul ? tebak({ topik: judul }).t : null;
    if (jd && rumpunDari(jd) === r[0]) { const n = ada.filter((x) => x.t === jd).length; return { t: n >= ada.length * 0.4 ? jd : r[0], s: ragu ? "perlu_dicek" : "otomatis" }; }
    if (r[1] < ada.length * 0.7) return { t: "campuran", s: ragu ? "perlu_dicek" : "otomatis" };
    return { t: t[1] >= ada.length * 0.7 ? t[0] : r[0], s: ragu ? "perlu_dicek" : "otomatis" };
  }

  // ---------- deskripsi + instruksi ----------
  const gabung = (l) => (l.length < 2 ? l.join("") : l.length === 2 ? l.join(" dan ") : l.slice(0, -1).join(", ") + ", dan " + l[l.length - 1]);
  // l: soal; nama(q): nama topik taksonomi untuk soal tanpa topik tulisan admin
  function deskripsi(l, o) {
    if (!l.length) return "";
    if (o.program === "SKD" && o.tipe === "FULL") return "Simulasi SKD lengkap: TWK, TIU, dan TKP dengan jumlah soal dan waktu seperti ujian CAT.";
    const n = new Map(); l.forEach((q) => { const k = String(q.topik || "").trim() || (o.nama && o.nama(q)) || ""; if (k) n.set(k, (n.get(k) || 0) + 1); });
    const t = [...n].sort((a, b) => b[1] - a[1]).map(([k]) => k), awal = `${l.length} soal ${o.tipe === "FULL" ? "Try Out " : ""}`;
    if (!t.length) return `${awal}${o.tipe === "FULL" ? "dengan pembahasan." : "latihan dengan pembahasan."}`;
    let j = Math.min(3, t.length), s;
    do { s = `${awal}tentang ${gabung(t.slice(0, j))}${t.length > j ? ", serta topik lain" : ""}.`; j--; } while (s.length > 150 && j > 0);
    return s;
  }
  // sama dengan pola di v3_26: aturan nilai dan sub-tes; jumlah soal dan waktu sudah tampil otomatis sebelum mulai
  function instruksi(l, o) {
    const full = o.tipe === "FULL", b = +o.benar || 0, sl = +o.salah || 0, salah = sl === 0 ? "salah atau kosong 0" : `salah ${sl}, kosong 0`, sub = new Set(l.map((q) => q.subtes));
    const pg = ["TWK", "TIU"].filter((k) => sub.has(k)), tkp = l.some((q) => q.bobot), kunci = l.some((q) => !q.bobot);
    return [full ? "Kerjakan seperti ujian sebenarnya: sendiri dan tanpa membuka catatan." : "Kerjakan sendiri dan tanpa membuka catatan.",
      kunci || !l.length ? (o.program === "SKD" && pg.length ? `${pg.join(" dan ")}: benar ${b}, ${salah}.` : `Pilih satu jawaban yang paling tepat. Benar ${b}, ${salah}.`) : "",
      tkp ? `${sub.has("TKP") ? "TKP" : "Soal berbobot"}: tiap pilihan bernilai 1 sampai 5, kosong 0.` : "",
      sl === 0 ? "Tidak ada pengurangan nilai, jadi jawab semua soal." : "",
      full ? "Setelah selesai, mulai dari pembahasan soal yang salah." : "Setelah selesai, baca pembahasan soal yang belum tepat."].filter(Boolean).join("\n");
  }
  const api = { tebak: jelaskan, tebakDasar: tebak, VERSI, paket, deskripsi, instruksi, rumpunDari };
  if (typeof window !== "undefined") window.KelompokOtomatis = api; else module.exports = api;
})();
