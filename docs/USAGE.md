# Umami — Usage

## Add a website to track

1. Log in at https://umami.stoat-perch.ts.net (admin / admin)
2. Go to **Websites** → **Add website**
3. Fill in **Name** and **Domain**
4. Copy the tracking script from **Settings** → **Tracking code**

Tracking script format:
```html
<script defer src="https://umami.stoat-perch.ts.net/script.js" data-website-id="<website-id>"></script>
```

Place this in the `<head>` section of the HTML pages you want to track.

## View analytics

1. Log in → Dashboard shows all tracked websites
2. Click a website name to see its analytics (page views, sessions, referrers, etc.)

## API access

Umami exposes a REST API. Get a token first:
```bash
curl -X POST https://umami.stoat-perch.ts.net/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"admin","password":"admin"}'
```

Then use the token in subsequent requests:
```bash
# List websites
curl -H "Authorization: Bearer <token>" https://umami.stoat-perch.ts.net/api/websites
```

## In-cluster access for tracking

If the tracked site is inside the cluster (like immich-public-proxy), use the in-cluster URL in the script src:
```html
<script defer src="http://umami.homelab.svc.cluster.local:3000/script.js" data-website-id="<website-id>"></script>
```

For public-facing sites (like seeni-photos via Funnel), use the tailnet URL so browsers can reach it.
