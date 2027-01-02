"""Stand-in for the API and Supabase Auth, for the iPhone simulator tour.

Answers on 127.0.0.1:8190 from data.json (made-up person, recorded from a local
test system), so the tour needs no account, secret or network service.
"""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

DATA = json.loads((Path(__file__).parent / 'data.json').read_text())
ROUTES = DATA['routes']
state = {'consent': False, 'chat': []}


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, value):
        body = b'' if value is None else json.dumps(value).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        # Lets a browser build use it too, to check data.json without a Mac.
        for name in ('Origin', 'Headers', 'Methods'):
            self.send_header(f'Access-Control-Allow-{name}', '*')
        self.end_headers()
        self.wfile.write(body)

    def handle_any(self):
        length = int(self.headers.get('Content-Length') or 0)
        sent = json.loads(self.rfile.read(length) or b'{}') if length else {}
        path = self.path.split('?')[0]
        if self.command == 'OPTIONS':
            return self.reply(204, None)
        key = f'{self.command} {self.path}'
        if path == '/auth/v1/token':
            return self.reply(200, DATA['session'])
        if path == '/auth/v1/user':
            return self.reply(200, DATA['session']['user'])
        if path.startswith('/auth/v1/logout'):
            return self.reply(204, None)
        if path == '/v1/chat/consent':
            if self.command != 'GET':
                state['consent'] = self.command == 'PUT'
            granted = {'granted': state['consent']}
            if state['consent']:
                granted['version'] = ROUTES['GET /v1/public/chat-disclosure']['json']['data']['version']
            return self.reply(200, {'data': granted})
        if path == '/v1/chat/messages' and self.command == 'POST':
            time.sleep(1)
            value = json.loads(json.dumps(ROUTES['POST /v1/chat/messages']['json']))
            value['data'][0]['content'] = sent.get('content', '')
            state['chat'] += value['data']
            return self.reply(201, value)
        if path == '/v1/chat/messages' and self.command == 'GET':
            return self.reply(200, {'data': state['chat']})
        found = ROUTES.get(key) or ROUTES.get(f'{self.command} {path}')
        if found is None:
            print('UNMATCHED', key, file=sys.stderr, flush=True)
            return self.reply(404, {'error': {'code': 'not_found', 'message': 'Not in the tour.'}})
        return self.reply(found['status'], found['json'])

    do_GET = do_POST = do_PUT = do_DELETE = do_PATCH = do_OPTIONS = handle_any

    def log_message(self, format, *args):
        print(format % args, file=sys.stderr, flush=True)


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', 8190), Handler).serve_forever()
