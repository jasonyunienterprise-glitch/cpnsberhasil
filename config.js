// =====================================================================
//  ISI DUA BARIS DI BAWAH INI dari Supabase:
//  Project Settings > API  (atau tombol "Connect" di halaman project)
//  - Project URL          -> SUPABASE_URL
//  - anon / public key    -> SUPABASE_ANON_KEY
//  (Kunci "anon" memang aman ditaruh di sini. JANGAN pakai "service_role".)
// =====================================================================
window.KONFIG = {
  SUPABASE_URL: "https://pkhenmxiqknwdwklcjxq.supabase.co",
  SUPABASE_ANON_KEY: "sb_publishable_-VsyhfEPziZZziCH3V48Ng_Dl72fl7j",

  NAMA_SITUS: "CPNS Berhasil",
  INSTAGRAM: "https://instagram.com/cpnsberhasil",
  LINK_GRUP: "https://linktr.ee/Berhasilcpns",

  // Nomor WhatsApp Business (format bebas, mis. 0812xxxx). Kosongkan "" untuk menyembunyikan tombol WhatsApp.
  WHATSAPP: "087776962430",
  WA_PESAN: "Halo admin CPNS Berhasil, saya ingin bertanya tentang try out.",

  // Harga CADANGAN (Rupiah). Harga yang tampil diatur admin di menu Admin > Harga Paket.
  // Nilai di bawah hanya dipakai bila database belum siap. Masa aktif dihitung sejak pembayaran berhasil.
  HARGA_PER_TO: 25000,
  MASA_AKTIF_BULAN: 12,
  PAKET: [
    { kode: "FULL_SKD", nama: "Full Akses SKD CPNS", program: "skd", harga: 150000 },
    { kode: "FULL_SKB", nama: "Full Akses SKB Hukum", program: "skb", harga: 150000 },
    { kode: "FULL_KOMBO", nama: "Paket Komplit SKD + SKB Hukum", program: "kombo", harga_dasar: 300000, harga: 250000 },
  ],
};
