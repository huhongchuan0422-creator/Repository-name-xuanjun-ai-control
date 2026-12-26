#!/bin/bash
set -euo pipefail
umask 077
install -d -m 700 '/var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374'
f=$(mktemp '/var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/part.XXXXXX')
printf %s 'oNYqmvjvZtoOlYLGlWsCC4YOd26nZy6N5JJxBBfDgIVD/9ogoy2F2JJ5Nku8Pd9YKSUu50ijI5zDdYNCJwYjl2lLoq9hpXTXpJP3vEhOUkOvc+1K3aS9bBvA5TV1x/pwtpsyf8t8r8l/wTBLu77oUvdmgX3i8D1QdjSof2Ivkai9BL2OMe+c42jngBYMpR+b4doxPEDwX6Cz3NG9HyO2HDtbuZ9n6N2f6gSfiX1lV04XRGh1yc8v4PA9BZCHrlgd57/6bZ8A6W/aHU5/fdPuC8t5UHUqzd/AEOxwMLkr2HWAWjqHmDD0rKqkhek+ttoAay6A6uJ/ibUoru1Iv+/Ks/QzQPfcaJBifJnW+LUxNQ4TihoJ70XKTbWz9NHulqHvOeT3VjIOJYEJ+wU7auDo8wWvuwKV' | base64 -d > "$f"
echo 'd925a8d599e5127629e79e1f8029ce9d6e0fb4a009594df65d1b9e7052678af8  '"$f" | sha256sum -c -
mv -f "$f" '/var/lib/xj-v5-saas-stage/ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/p9'
