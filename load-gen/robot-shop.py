import logging
import os
from random import choice, randint

from locust import HttpUser, between, task

log = logging.getLogger('robot-shop')

# Source IPs to spread load across. Cart rate-limits per client IP and trusts
# X-Forwarded-For from private (in-cluster) hops, so each fake IP gets its own
# rate-limit bucket.
FAKE_IP_ADDRESSES = [
    '156.33.241.5',
    '34.196.93.245',
    '98.142.103.241',
    '192.241.230.151',
    '46.114.35.116',
    '52.77.99.130',
    '60.242.161.215'
]

ERROR_ENABLED = os.environ.get('ERROR') == '1'


class UserBehavior(HttpUser):
    wait_time = between(0.5, 2)

    def on_start(self):
        self.headers = {'x-forwarded-for': choice(FAKE_IP_ADDRESSES)}
        log.debug('Starting user session from %s', self.headers['x-forwarded-for'])

    # `name=` groups URLs that contain ids/skus into one row in Locust's
    # statistics; without it every cart id becomes its own entry and the stats
    # table (and memory) grows without bound.
    def get(self, url, name=None):
        return self._send(self.client.get(url, headers=self.headers, name=name))

    def post(self, url, json=None, name=None):
        return self._send(self.client.post(url, json=json, headers=self.headers, name=name))

    def put(self, url, name=None):
        return self._send(self.client.put(url, headers=self.headers, name=name))

    # The session cookies are Secure (the public site is HTTPS-only) and a
    # cookie jar never sends a Secure cookie to an http:// URL. In the cluster
    # load-gen talks plain HTTP to web:8080, behind the TLS edge, so clear the
    # flag on the cookies it receives; otherwise every authenticated call
    # (cart, shipping, payment) gets 401.
    def _send(self, res):
        for cookie in self.client.cookies:
            cookie.secure = False
        return res

    # Sessions are cookies (rs_access JWT + rs_refresh) set by the user
    # service; Locust's client keeps them per simulated user like a browser.
    @task(1)
    def login(self):
        res = self.post(
            '/api/user/login',
            json={'name': 'user', 'password': 'password'}
        )
        log.debug('login %s', res.status_code)
        if res.status_code != 200:
            return

        self.get('/api/user/history/user', name='/api/user/history/[id]')

        # back to a guest session, so the shop flow below never shares the
        # single seeded account's cart between simulated users
        self.post('/api/user/logout', json={})

    @task(4)
    def shop(self):
        # Home
        self.get('/')

        # Session id: reuses this simulated user's guest session (cookie) or
        # starts a new one; cart/shipping/payment calls below are only let
        # through by web nginx for this id
        res = self.get('/api/user/uniqueid')
        if res.status_code != 200:
            log.info('uniqueid failed: %s', res.status_code)
            return
        uniqueid = res.json().get('uuid')
        if not uniqueid:
            return

        self.get('/api/catalogue/categories')

        res = self.get('/api/catalogue/products')
        if res.status_code != 200:
            log.info('products failed: %s', res.status_code)
            return

        in_stock = [p for p in res.json() if p.get('instock', 0) > 0]
        if not in_stock:
            log.info('no in-stock products')
            return

        # Browse, rate and add a couple of products
        for _ in range(2):
            item = choice(in_stock)
            sku = item['sku']

            if randint(1, 10) <= 3:
                self.put(f'/api/ratings/api/rate/{sku}/{randint(1, 5)}',
                         name='/api/ratings/api/rate/[sku]/[score]')

            self.get(f'/api/catalogue/product/{sku}', name='/api/catalogue/product/[sku]')
            self.get(f'/api/ratings/api/fetch/{sku}', name='/api/ratings/api/fetch/[sku]')
            self.get(f'/api/cart/add/{uniqueid}/{sku}/1', name='/api/cart/add/[id]/[sku]/[qty]')

        # View cart and change a quantity
        res = self.get(f'/api/cart/cart/{uniqueid}', name='/api/cart/cart/[id]')
        if res.status_code != 200:
            return

        items = [i for i in res.json().get('items', []) if i.get('sku') != 'SHIP']
        if items:
            item = choice(items)
            self.get(f'/api/cart/update/{uniqueid}/{item["sku"]}/2',
                     name='/api/cart/update/[id]/[sku]/[qty]')

        # Shipping
        res = self.get('/api/shipping/codes')
        if res.status_code != 200:
            return
        codes = res.json()
        if not codes:
            return
        code = choice(codes)

        res = self.get(f'/api/shipping/cities/{code["code"]}', name='/api/shipping/cities/[code]')
        if res.status_code != 200:
            return
        cities = res.json()
        if not cities:
            log.info('no cities for %s', code['code'])
            return
        city = choice(cities)

        # calc returns {cityId, distance, cost, location}; confirm only needs
        # cityId - the server recomputes the cost itself
        res = self.get(f'/api/shipping/calc/{city["id"]}', name='/api/shipping/calc/[id]')
        if res.status_code != 200:
            return

        res = self.post(f'/api/shipping/confirm/{uniqueid}', json=res.json(),
                        name='/api/shipping/confirm/[id]')
        if res.status_code != 200:
            return

        # Payment (the server reads the cart itself; no body needed)
        res = self.post(f'/api/payment/pay/{uniqueid}', name='/api/payment/pay/[id]')
        log.debug('payment %s', res.status_code)

    @task(1)
    def error(self):
        # Deliberately pay for someone else's cart -> rejected by the auth
        # gateway in web nginx (401/403). Only scheduled when ERROR=1 (see
        # weight adjustment below).
        self.post('/api/payment/pay/partner-57', name='/api/payment/pay/[error]')


# Drop the error task entirely unless ERROR=1, so it does not take a share of
# iterations doing nothing.
if not ERROR_ENABLED:
    UserBehavior.tasks = [t for t in UserBehavior.tasks if t is not UserBehavior.error]
