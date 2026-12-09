// k6 load test for the shared hub's read paths. Run against a STAGING project only.
//   k6 run -e HUB_URL=https://<staging>.supabase.co -e KEY=<publishable key> \
//          -e TOKEN=<test user access token> -e UNIVERSITY=alasala scripts/loadtest/hub-read.js
// See docs/SCALING.md for pass criteria.
import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  stages: [
    { duration: '1m', target: 500 },
    { duration: '3m', target: 2000 },
    { duration: '1m', target: 0 },
  ],
  thresholds: {
    http_req_duration: ['p(95)<400'],
    http_req_failed: ['rate<0.01'],
  },
};

const base = __ENV.HUB_URL;
const university = __ENV.UNIVERSITY || 'alasala';
const headers = {
  apikey: __ENV.KEY,
  Authorization: `Bearer ${__ENV.TOKEN}`,
  Accept: 'application/json',
};

export default function () {
  const feed = http.get(
    `${base}/rest/v1/posts?select=id,course_code,body,created_at&university_id=eq.${university}&order=created_at.desc&limit=40`,
    { headers, tags: { name: 'community feed' } },
  );
  check(feed, { 'feed 200': (r) => r.status === 200 });

  const market = http.get(
    `${base}/rest/v1/listings?select=id,title,price,photo_paths,created_at&university_id=eq.${university}&order=created_at.desc&limit=40`,
    { headers, tags: { name: 'market' } },
  );
  check(market, { 'market 200': (r) => r.status === 200 });

  // A student reads for a while before scrolling again.
  sleep(3 + Math.random() * 4);
}
