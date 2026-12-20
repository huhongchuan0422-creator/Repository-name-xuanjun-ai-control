#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,json,zlib,base64,hashlib,tempfile,subprocess
from pathlib import Path
root=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf/preview')
index=root/'index.html'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
if sha(old)!='3adff349bfed1fd0c48a415fa61a1a23ade2d8bfb0fae7668cd5f45df5234387':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
data=zlib.decompress(base64.b64decode('eJylVluPGzUUfp9fMaui2CYbb7ZcJDJ1V1XZiqJSJBYQUC2VY5/JmJ2xs7Yn2ZDkCZDaviBeQNyEEOIBgQRIIFAlXvgt7Vb8C+S5ZG9dQOIlGR+fy3eOj79jjAm7PI9UiqdKSzOlb7z41AvG+TXGSi0hVRokseBLq5NIGO18XNqcoQ1ROm8KsBsCtAe7cWEIGlLlHWr1cqX3HLu1m0RpqYVXRseNzg2l9zCZR3GtyJk0oixAeyoscA/bOYQVRhyRJIo5zSykrLR5wqmHA3/VaA/aM3R456NHn71/+OV7jz6/hxJORc6du8kLYEjzichULlES1UjouHQZ5iSps4l5Ei0bpC7jFuS5KIal90YHKLXiqTCZKQAlzZafjYG1FivhccwPP/j5wf3vH313/69PfkErl0aLXIk9Fo5jhWO/BDvbgRyENxajW5J73psoCaYH2tsZA2F2EdmilS0mbeULM1Q5/Id8asVToFvh+aAbjRbzyRSS6Dz8dGi8N4XmkwpzOB0L+tbm7hblqQeLa7+rNDLgEiw70TTrglt5UpREQUadn+VAhXOvwoFnSCo3zvlsMMyN2EsKbkdKD/pxP958enyQjLmUSo8Gm/3xQTI0VoIdbI4PYmdyJeMLQkqZPtNs9CyXqnSV7qq5xzkXwOrL07Sx5hN2XuoXqqTXQ6swzSdbNFXW+eZEroZKJFGsUhwUOp3wSzUctAo7apgrPVpjTalJpVDXrJEkLYopz3Pw5wI520O1wS46ciGM9tbk7lwntD4ZXl1qV1mqFOdG8CCgGXcZYwxd4EKYUnuHOp3WJ5njOuAWHXMLuk2RMdaqbNUKg3Z9Jjp3TjnPtQ8wECFNJWpQZBnFkDtouodaKMwE8FF2YyX2wJ5/UgVXOqbS8tT3at02wXrV6TwmUzMBO1EwRYvF2U1R+p6FqmMQCbR35Ozxpxz6mTQKdW6VJIniZZVa1e9HiS2TSMM0fqn0VeCXhw7sBCyuIhJq6jX+l96cVxfyhnJ+4G0JS/I/vYY6Pt5tM2m4lNsT0D7sgQaLUaiYyLgeAVqvwyTVX0gyBx872Gf9Y+NE5MAtJnMH+91ukhqLm4ESm7QmffJPA2MZcTfTIl75s5BacFk9mmrfSe1RSeZgP4lib2fhAGvpCDyrXegwDAIVtFuW8SlXPk7BiwyfHZd8rDZQN5itzwUXGQyQNj3njQW0LixI0F7x3A2Q4wX0jFUjpdG6BaksCD9AYK2xaN2pkeb54MrQWL9TfVOvCjClx8/2+30S6h1XDbdmqdkjPrNmGm8HY1xvNePQ0nec0bVsmaxSnIBVqQLJCnY5jAmTxsUWLR3Y20qG7nbeKj1Cnc7G2+XtW7yX9nvP7c4vPr18YoN6cB4XrTbpdHBBG0647Tz3pQseXt9+5fq169vPo8XiirV8RpWr/nFBx9a8A8I7Qo4Q8aayI/AYFYBIEpJrcWJOVs+V1kIwfMxk9U4hhApTjs0xzeEZ3/VlVTJwL+wvFkeBhmSx4G1ua4wN2+/FYnUnMiUl6GOAVIpFKB8f5rDGWLgRi4WgorQWtJitMYau3nwTLRZrN8tiCJYqt8NTuK49jAINhFvPlVZ6dA00CabHBZdY/z9YvubAnTQNkkusf6ZwkntggQSe5x5wc/yCwsFYWajOTlexAr+30kubsHlxa7V8crPf7w9Wy7agazj4piPwr6oCMLkcIlBtppicPT9fDfTDj396cP/+wzu/x39+i7qnSrGx2e8T6s01dQASXyRdFD/88MfDe78e3v0mvADbaXCcDMJ3FSSw6emNLor//C1+ePe7B398GqPuqWJ1UXz4w9dBA3WrRLy5YQTPIaSxU90IjN7NeldvovV5uI9vGQ0DdMUpvrETCC7jCi0rlHd+OvziqwBxKbgX2XwZLc8nyDEfgcvMNBBBRVX/xKZBOVMy8EngMnLsYXZWeaKcGqpc+VlLwCdeonUjbzWkOJgYJY/YkiTR6juJliT8/g1pgXO3'))
if sha(data)!='fe9c66abf760c4a0192c673c44ec48c8a5ed005beaf0b52212583bc22a9da8d8':sys.exit(32)
subprocess.run(['node-22','--check','-'],input=data,check=True)
write(root/'benefit-entry-fe9c66ab.js',data)
if read('benefit-entry-fe9c66ab.js')!=data:sys.exit(33)
new=old.replace(b'</body>',b'<script src="benefit-entry-fe9c66ab.js"></script></body>')
if sha(new)!='5847c9dee0298faa28a56790a9ee2654e10ce5d2e3f053a1e2cb5a0270c63040':sys.exit(34)
backup=Path(tempfile.mkdtemp(prefix='v5-benefit-entry-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

