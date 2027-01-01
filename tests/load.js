import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  summaryTrendStats: [
    'avg',
    'min',
    'med',
    'max',
    'p(90)',
    'p(95)',
    'p(99)',
    'count'
  ],
  stages: [
    { duration: '30s', target: 5 },
    { duration: '1m', target: Number(__ENV.PEAK || 35) },
    { duration: '2m', target: Number(__ENV.PEAK || 35) },
    { duration: '30s', target: 0 },
  ],
  noConnectionReuse: true,
  thresholds: { checks: ['rate>0.99'], http_req_failed: ['rate<0.01'] },
};
export default function () {
  const student = 1 + ((__VU + __ITER) % 100);
  const body = JSON.stringify({ student, password: __ENV.DEMO_PASSWORD });
  const res = http.post('http://api:8080/api/result', body, {
    headers: { 'Content-Type': 'application/json' }, timeout: '5s',
  });
  check(res, {
    'correct result': r => r.status === 200 && r.json('score') === 40 + student % 61,
  });
  sleep(0.1);
}
