const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

// Muat file .env secara otomatis tanpa perlu npm install
function loadEnvFile() {
  const envPath = path.join(__dirname, '.env');
  if (!fs.existsSync(envPath)) return;
  const lines = fs.readFileSync(envPath, 'utf8').split(/\r?\n/);
  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eqIndex = line.indexOf('=');
    if (eqIndex <= 0) continue;
    const key = line.slice(0, eqIndex).trim();
    let value = line.slice(eqIndex + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (!process.env[key]) {
      process.env[key] = value;
    }
  }
}

loadEnvFile();

const PORT = Number(process.env.PORT || 3001);
const MIDTRANS_IS_PRODUCTION =
  String(process.env.MIDTRANS_IS_PRODUCTION || 'false').toLowerCase() === 'true';
const MIDTRANS_SERVER_KEY = (process.env.MIDTRANS_SERVER_KEY || '').trim();
const MIDTRANS_CLIENT_KEY = (process.env.MIDTRANS_CLIENT_KEY || '').trim();

const SNAP_BASE_URL = MIDTRANS_IS_PRODUCTION
  ? 'https://app.midtrans.com/snap/v1/transactions'
  : 'https://app.sandbox.midtrans.com/snap/v1/transactions';

const CORE_API_BASE_URL = MIDTRANS_IS_PRODUCTION
  ? 'https://api.midtrans.com/v2'
  : 'https://api.sandbox.midtrans.com/v2';

function isKeyConfigured() {
  return (
    MIDTRANS_SERVER_KEY.length > 10 &&
    !MIDTRANS_SERVER_KEY.includes('ISI_SERVER_KEY')
  );
}

function getAuthHeader() {
  const encoded = Buffer.from(`${MIDTRANS_SERVER_KEY}:`).toString('base64');
  return `Basic ${encoded}`;
}

function mapEnabledPayments(paymentType) {
  switch (String(paymentType || '').toLowerCase()) {
    case 'qris':
      return ['other_qris', 'gopay'];
    case 'gopay':
      return ['gopay'];
    case 'shopeepay':
      return ['shopeepay'];
    case 'bca_va':
      return ['bca_va'];
    case 'bri_va':
      return ['bri_va'];
    case 'echannel':
    case 'mandiri_va':
      return ['echannel'];
    default:
      return ['other_qris', 'gopay', 'shopeepay', 'bca_va', 'bri_va', 'echannel'];
  }
}

function sendJson(res, statusCode, payload) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  });
  res.end(JSON.stringify(payload));
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let data = '';
    req.on('data', (chunk) => {
      data += chunk;
      if (data.length > 1e6) {
        reject(new Error('Payload terlalu besar'));
      }
    });
    req.on('end', () => {
      if (!data.trim()) return resolve({});
      try {
        resolve(JSON.parse(data));
      } catch (_) {
        reject(new Error('Format JSON tidak valid'));
      }
    });
    req.on('error', reject);
  });
}

async function handleCreateTransaction(req, res) {
  if (!isKeyConfigured()) {
    return sendJson(res, 500, {
      ok: false,
      error:
        'MIDTRANS_SERVER_KEY belum diisi di midtrans_backend/.env. Salin Server Key dari dashboard.sandbox.midtrans.com lalu restart server.',
    });
  }

  let body;
  try {
    body = await readJsonBody(req);
  } catch (err) {
    return sendJson(res, 400, { ok: false, error: err.message });
  }

  const amount = Math.round(Number(body.amount || 0));
  if (!Number.isFinite(amount) || amount < 1000) {
    return sendJson(res, 400, {
      ok: false,
      error: 'Nominal pembayaran tidak valid (minimal Rp1.000).',
    });
  }

  const orderId =
    String(body.order_id || '').trim() ||
    `PARVE-${Date.now()}-${Math.floor(1000 + Math.random() * 9000)}`;
  const description = String(body.description || 'Pembayaran Layanan PARVE')
    .trim()
    .slice(0, 50);
  const enabledPayments = mapEnabledPayments(body.payment_type);

  const customerName = String(body.customer_name || 'Pelanggan PARVE').trim();
  const customerEmail = String(body.customer_email || 'user@parve.id').trim();
  const customerPhone = String(body.customer_phone || '081234567890').trim();

  const snapPayload = {
    transaction_details: {
      order_id: orderId,
      gross_amount: amount,
    },
    item_details: [
      {
        id: 'PARVE-ITEM',
        price: amount,
        quantity: 1,
        name: description,
      },
    ],
    customer_details: {
      first_name: customerName,
      email: customerEmail,
      phone: customerPhone,
    },
    enabled_payments: enabledPayments,
  };

  try {
    const midtransRes = await fetch(SNAP_BASE_URL, {
      method: 'POST',
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        Authorization: getAuthHeader(),
      },
      body: JSON.stringify(snapPayload),
    });

    const data = await midtransRes.json().catch(() => ({}));
    if (!midtransRes.ok || !data.redirect_url) {
      const errMsg = Array.isArray(data.error_messages)
        ? data.error_messages.join(', ')
        : data.status_message || `Midtrans error (${midtransRes.status})`;
      return sendJson(res, midtransRes.status || 502, {
        ok: false,
        error: errMsg,
        details: data,
      });
    }

    console.log(
      `[Midtrans Snap] Created ${orderId} | Rp${amount.toLocaleString('id-ID')} | ${enabledPayments.join(',')}`
    );

    return sendJson(res, 200, {
      ok: true,
      order_id: orderId,
      token: data.token,
      redirect_url: data.redirect_url,
      enabled_payments: enabledPayments,
      client_key: MIDTRANS_CLIENT_KEY,
    });
  } catch (err) {
    return sendJson(res, 502, {
      ok: false,
      error: `Gagal menghubungi Midtrans Sandbox: ${err.message}`,
    });
  }
}

async function handleCheckStatus(req, res, orderId) {
  if (!isKeyConfigured()) {
    return sendJson(res, 500, {
      ok: false,
      error: 'MIDTRANS_SERVER_KEY belum diisi di midtrans_backend/.env.',
    });
  }

  try {
    const statusUrl = `${CORE_API_BASE_URL}/${encodeURIComponent(orderId)}/status`;
    const midtransRes = await fetch(statusUrl, {
      method: 'GET',
      headers: {
        Accept: 'application/json',
        Authorization: getAuthHeader(),
      },
    });

    const data = await midtransRes.json().catch(() => ({}));
    const txStatus = String(data.transaction_status || '').toLowerCase();
    const fraudStatus = String(data.fraud_status || '').toLowerCase();

    // Status 404 dari Midtrans berarti user baru buka link Snap tapi belum klik metode bayar
    if (midtransRes.status === 404 || data.status_code === '404') {
      return sendJson(res, 200, {
        ok: true,
        order_id: orderId,
        transaction_status: 'waiting_selection',
        is_paid: false,
        is_failed: false,
        message: 'Menunggu pelanggan memilih & menyelesaikan pembayaran di halaman Midtrans.',
      });
    }

    const isPaid =
      txStatus === 'settlement' ||
      (txStatus === 'capture' && fraudStatus !== 'challenge');
    const isFailed = ['deny', 'cancel', 'expire', 'failure'].includes(txStatus);

    return sendJson(res, 200, {
      ok: true,
      order_id: orderId,
      transaction_status: txStatus || 'pending',
      fraud_status: fraudStatus,
      payment_type: data.payment_type || '',
      gross_amount: data.gross_amount || '',
      is_paid: isPaid,
      is_failed: isFailed,
      status_message: data.status_message || '',
    });
  } catch (err) {
    return sendJson(res, 502, {
      ok: false,
      error: `Gagal cek status transaksi: ${err.message}`,
    });
  }
}

async function handleWebhook(req, res) {
  let body;
  try {
    body = await readJsonBody(req);
  } catch (err) {
    return sendJson(res, 400, { ok: false, error: err.message });
  }

  const orderId = String(body.order_id || '');
  const statusCode = String(body.status_code || '');
  const grossAmount = String(body.gross_amount || '');
  const incomingSignature = String(body.signature_key || '');

  const expectedSignature = crypto
    .createHash('sha512')
    .update(`${orderId}${statusCode}${grossAmount}${MIDTRANS_SERVER_KEY}`)
    .digest('hex');

  if (!incomingSignature || incomingSignature !== expectedSignature) {
    console.warn(`[Midtrans Webhook] Signature tidak valid untuk ${orderId}`);
    return sendJson(res, 403, { ok: false, error: 'Invalid signature_key' });
  }

  console.log(
    `[Midtrans Webhook] Verified ${orderId} -> ${body.transaction_status} (${body.payment_type})`
  );
  return sendJson(res, 200, { ok: true, received: true });
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    });
    return res.end();
  }

  const parsedUrl = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const pathname = parsedUrl.pathname;

  if (req.method === 'GET' && pathname === '/health') {
    return sendJson(res, 200, {
      ok: true,
      service: 'parve-midtrans-backend',
      mode: MIDTRANS_IS_PRODUCTION ? 'production' : 'sandbox',
      configured: isKeyConfigured(),
      port: PORT,
    });
  }

  if (req.method === 'POST' && pathname === '/api/midtrans/create-transaction') {
    return handleCreateTransaction(req, res);
  }

  if (req.method === 'GET' && pathname.startsWith('/api/midtrans/status/')) {
    const orderId = decodeURIComponent(
      pathname.replace('/api/midtrans/status/', '').trim()
    );
    if (!orderId) {
      return sendJson(res, 400, { ok: false, error: 'orderId wajib diisi' });
    }
    return handleCheckStatus(req, res, orderId);
  }

  if (req.method === 'POST' && pathname === '/api/midtrans/webhook') {
    return handleWebhook(req, res);
  }

  return sendJson(res, 404, { ok: false, error: 'Endpoint tidak ditemukan' });
});

server.listen(PORT, () => {
  console.log('====================================================');
  console.log(` PARVE Midtrans Snap Backend aktif di http://localhost:${PORT}`);
  console.log(` Mode       : ${MIDTRANS_IS_PRODUCTION ? 'PRODUCTION' : 'SANDBOX'}`);
  console.log(
    ` Server Key : ${isKeyConfigured() ? 'TERKONFIGURASI' : 'BELUM DIISI (isi midtrans_backend/.env)'}`
  );
  console.log('====================================================');
});
