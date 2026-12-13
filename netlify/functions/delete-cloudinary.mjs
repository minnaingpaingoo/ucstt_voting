import crypto from "node:crypto";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

function jsonResponse(body, status = 200) {
  return Response.json(body, { status, headers: CORS_HEADERS });
}

function extractCloudinaryPublicId(secureUrl) {
  if (typeof secureUrl !== "string") return "";
  const marker = "/image/upload/";
  const idx = secureUrl.indexOf(marker);
  if (idx === -1) return "";

  let afterUpload = secureUrl.substring(idx + marker.length);
  afterUpload = afterUpload.replace(/^v\d+\//, "");
  const dotIdx = afterUpload.lastIndexOf(".");
  return dotIdx !== -1 ? afterUpload.substring(0, dotIdx) : afterUpload;
}

async function verifyFirebaseIdToken(idToken, firebaseWebApiKey) {
  const resp = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=${encodeURIComponent(firebaseWebApiKey)}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ idToken }),
    },
  );
  if (!resp.ok) return null;
  const data = await resp.json();
  const user = Array.isArray(data.users) ? data.users[0] : null;
  return user?.email ? user.email.trim().toLowerCase() : null;
}

async function isFirestoreAdmin(projectId, email, idToken) {
  // 1. Direct document lookup: Admin/{email}
  const docUrl = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/databases/(default)/documents/Admin/${encodeURIComponent(email)}`;
  const docResp = await fetch(docUrl, {
    headers: { Authorization: `Bearer ${idToken}` },
  });
  if (docResp.ok) return true;

  // 2. Fallback structured query: Admin where Email == email
  const queryUrl = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/databases/(default)/documents:runQuery`;
  const queryResp = await fetch(queryUrl, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${idToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: "Admin" }],
        where: {
          fieldFilter: {
            field: { fieldPath: "Email" },
            op: "EQUAL",
            value: { stringValue: email },
          },
        },
        limit: 1,
      },
    }),
  });
  if (!queryResp.ok) return false;
  const rows = await queryResp.json();
  return Array.isArray(rows) && rows.some((row) => Boolean(row.document));
}

export default async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const authHeader = req.headers.get("authorization") || "";
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  if (!match) {
    return jsonResponse({ error: "Missing Authorization Bearer token" }, 401);
  }
  const idToken = match[1];

  const firebaseWebApiKey = Netlify.env.get("FIREBASE_WEB_API_KEY");
  const firebaseProjectId =
    Netlify.env.get("FIREBASE_PROJECT_ID") || "ucstt-voting";
  const cloudName = Netlify.env.get("CLOUDINARY_CLOUD_NAME");
  const apiKey = Netlify.env.get("CLOUDINARY_API_KEY");
  const apiSecret = Netlify.env.get("CLOUDINARY_API_SECRET");

  if (!firebaseWebApiKey || !cloudName || !apiKey || !apiSecret) {
    return jsonResponse(
      { error: "Server environment variables are not configured." },
      500,
    );
  }

  const email = await verifyFirebaseIdToken(idToken, firebaseWebApiKey);
  if (!email) {
    return jsonResponse({ error: "Invalid or expired Firebase ID token" }, 401);
  }

  const isAdmin = await isFirestoreAdmin(firebaseProjectId, email, idToken);
  if (!isAdmin) {
    return jsonResponse({ error: "Admin privileges required" }, 403);
  }

  let body;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON body" }, 400);
  }

  const publicId = extractCloudinaryPublicId(body?.secureUrl);
  if (!publicId) {
    return jsonResponse({ result: "ignored", reason: "Not a Cloudinary URL" });
  }

  const timestamp = Math.floor(Date.now() / 1000).toString();
  const toSign = `public_id=${publicId}&timestamp=${timestamp}${apiSecret}`;
  const signature = crypto.createHash("sha1").update(toSign).digest("hex");

  const form = new URLSearchParams({
    public_id: publicId,
    api_key: apiKey,
    timestamp,
    signature,
  });

  const destroyResp = await fetch(
    `https://api.cloudinary.com/v1_1/${encodeURIComponent(cloudName)}/image/destroy`,
    {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form.toString(),
    },
  );

  const destroyJson = await destroyResp.json();
  return jsonResponse(destroyJson, destroyResp.status);
};
