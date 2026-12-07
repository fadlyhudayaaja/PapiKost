const schema = {
  type: 'OBJECT',
  properties: {
    search: {type: 'BOOLEAN'},
    type: {type: 'STRING', enum: ['ALL', 'PUTRI', 'PUTRA', 'CAMPUR']},
    maxPrice: {type: 'NUMBER'},
    priceMatch: {type: 'STRING', enum: ['EXACT', 'AT_MOST', 'BELOW']},
    split: {type: 'BOOLEAN'},
    area: {type: 'STRING'},
    facilities: {type: 'ARRAY', items: {type: 'STRING'}},
    answer: {type: 'STRING'},
  },
  required: ['search', 'type', 'maxPrice', 'priceMatch', 'split', 'area', 'facilities', 'answer'],
};

export async function interpret(message) {
  // A simple price lookup is unambiguous and works even when Gemini is busy.
  const priceOnly = message.trim().match(
    /^(?:cari\s+)?(?:kos(?:t)?|kamar)\s+(?:harga\s+)?(?:(maksimal|maks|budget|di bawah|dibawah|kurang dari|<|<=)\s*)?(?:rp\.?\s*)?(\d+(?:[.,]\d+)?)\s*(juta|jt|ribu|rb)(?:\s*(?:per\s+bulan|\/bulan))?[.!?]?$/i
  );
  if (priceOnly) {
    const [, qualifier, amount, unit] = priceOnly;
    const factor = /^(jt|juta)$/i.test(unit) ? 1_000_000 : 1_000;
    const price = Math.round(Number(amount.replace(',', '.')) * factor);
    if (Number.isSafeInteger(price) && price > 0) {
      const priceMatch = !qualifier ? 'EXACT' :
        /^(di\s?bawah|kurang dari|<)$/i.test(qualifier) ? 'BELOW' : 'AT_MOST';
      return {search:true, type:'ALL', maxPrice:price, priceMatch, split:false,
        area:'', facilities:[], answer:''};
    }
  }
  if (!process.env.GEMINI_API_KEY) throw new Error('Gemini belum dikonfigurasi.');
  const model = process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite';
  const response = await fetch('https://generativelanguage.googleapis.com/v1beta/models/' +
    encodeURIComponent(model) + ':generateContent', {
    method: 'POST', signal: AbortSignal.timeout(25000),
    headers: {'Content-Type': 'application/json', 'x-goog-api-key': process.env.GEMINI_API_KEY},
    body: JSON.stringify({
      systemInstruction: {parts: [{text:
        'Anda PapiBot di aplikasi pencarian kost Medan. Untuk pencarian katalog, ekstrak kriteria eksplisit. ' +
        'maxPrice adalah nominal harga sewa bulanan dalam rupiah, 0 bila tidak disebut. ' +
        'priceMatch EXACT untuk harga tanpa pembatas (kos putri 2 juta = tepat 2000000), ' +
        'BELOW untuk di bawah/kurang dari, AT_MOST untuk maksimal, anggaran, atau tanpa harga. ' +
        'split true hanya jika patungan diminta. ' +
        'area diisi nama area atau kampus saja. Gunakan string kosong, daftar kosong, dan ALL jika tanpa filter. ' +
        'Untuk pencarian, kosongkan answer. Untuk pertanyaan lain, jawab singkat dalam bahasa Indonesia tentang PapiKost. ' +
        'Penyewa dan teman patungan harus terverifikasi. Undangan teman harus disetujui sebelum pemilik memutuskan. ' +
        'Jangan mengarang data kamar, jarak, transaksi, atau status akun.'}]},
      contents: [{role: 'user', parts: [{text: message}]}],
      generationConfig: {responseMimeType: 'application/json', responseSchema: schema},
    }),
  });
  if (!response.ok) throw new Error('Gemini HTTP ' + response.status);
  const result = await response.json();
  const parts = result.candidates?.[0]?.content?.parts ?? [];
  const filters = JSON.parse(parts.filter(p => !p.thought).map(p => p.text ?? '').join(''));
  if (typeof filters.search !== 'boolean' || !schema.properties.type.enum.includes(filters.type) ||
      !Number.isFinite(filters.maxPrice) || filters.maxPrice < 0 ||
      !schema.properties.priceMatch.enum.includes(filters.priceMatch) || typeof filters.split !== 'boolean' ||
      typeof filters.area !== 'string' || !Array.isArray(filters.facilities) ||
      !filters.facilities.every(item => typeof item === 'string') || typeof filters.answer !== 'string') {
    throw new Error('Respons Gemini tidak valid');
  }
  return filters;
}

const normalize = value => String(value ?? '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '');

export async function catalogReply(db, filters) {
  if (!filters.search) return {answer: filters.answer || 'Kost seperti apa yang Anda cari?', rooms: []};
  const price = filters.maxPrice;
  function matchesPrice(value) {
    if (!Number.isFinite(value)) return false;
    if (!price) return true;
    if (filters.priceMatch === 'EXACT') return value === price;
    if (filters.priceMatch === 'BELOW') return value < price;
    return value <= price;
  }
  const snapshot = await db.collection('kost').where('verificationStatus', '==', 'ACC')
    .select('name','address','city','type','pricePerMonth','availableRooms','isSplitBillAvailable',
      'imageUrls','facilities').get();
  const rooms = snapshot.docs.map(doc => ({...doc.data(), id: doc.id})).filter(r =>
    r.availableRooms > 0 && typeof r.name === 'string' && typeof r.address === 'string' &&
    matchesPrice(r.pricePerMonth) && (filters.type === 'ALL' || filters.type === r.type) &&
    (!filters.split || r.isSplitBillAvailable) &&
    [r.name, r.address, r.city].some(s => normalize(s).includes(normalize(filters.area))) &&
    filters.facilities.every(f => (r.facilities ?? []).some(s => normalize(s) === normalize(f)))
  ).sort((a,b) => a.pricePerMonth - b.pricePerMonth).slice(0,3);
  if (price) {
    const label = filters.priceMatch === 'EXACT' ? 'tepat' :
      filters.priceMatch === 'BELOW' ? 'di bawah' : 'maksimal';
    const amount = new Intl.NumberFormat('id-ID').format(price);
    const description = 'dengan harga ' + label + ' Rp' + amount + ' per bulan';
    return {rooms, answer: rooms.length ? 'Berikut pilihan kamar ' + description + '.' :
      'Belum ada kamar tersedia ' + description + ' yang cocok dengan pencarian Anda.'};
  }
  return {rooms, answer: rooms.length ? 'Berikut pilihan kamar tersedia yang sesuai dengan pencarian Anda.' :
    'Belum ada kamar tersedia yang cocok. Coba ubah area, anggaran, atau fasilitas.'};
}

export function papibotHandler({baseUrl, verify, db}) {
  const path = new URL(baseUrl).pathname.replace(/\/+$/, '') + '/v1/papibot/chat';
  const limits = new Map();
  return async (req, res, next) => {
    if (req.url?.split('?')[0] !== path) return next(req, res);
    function reply(status, data) {
      res.writeHead(status, {'Content-Type':'application/json', 'Cache-Control':'no-store'});
      res.end(JSON.stringify(data));
    }
    if (req.method !== 'POST') return reply(405, {message:'Gunakan POST.'});
    try {
      const token = req.headers.authorization?.match(/^Bearer (\S+)$/)?.[1];
      const user = token && await verify(token).catch(() => null);
      if (!user?.uid) return reply(401, {message:'Silakan masuk kembali.'});
      const chunks = [];
      let size = 0;
      for await (const chunk of req) {
        size += chunk.length;
        if (size > 8192) return reply(413, {message:'Pesan terlalu panjang.'});
        chunks.push(chunk);
      }
      let message;
      try { message = JSON.parse(Buffer.concat(chunks)).message?.trim(); } catch { /* invalid input */ }
      if (!message || message.length > 1500) return reply(400, {message:'Gunakan pesan 1–1500 karakter.'});
      const store = db();
      const profile = (await store.collection('users').doc(user.uid).get()).data();
      if (!profile || profile.isActive === false) return reply(403, {message:'Akun tidak aktif.'});
      const now = Date.now();
      for (const [id, record] of limits) if (record.until <= now) limits.delete(id);
      const record = limits.get(user.uid) ?? {count:0, until:now + 60000};
      if (++record.count > 10) return reply(429, {message:'Coba lagi dalam satu menit.'});
      limits.set(user.uid, record);
      reply(200, await catalogReply(store, await interpret(message)));
    } catch (e) {
      if (/^Gemini HTTP \d+$/.test(e.message)) console.warn(e.message);
      reply(503, {message:'Layanan PapiBot belum tersedia.'});
    }
  };
}
