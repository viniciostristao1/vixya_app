#!/usr/bin/env bash
# Vídeos de teste com o tempo escrito na imagem: dá para ver se o corte caiu no lugar.
set -euo pipefail
mkdir -p midia
hora="drawtext=text='%{pts\:hms}':fontsize=h/9:x=(w-tw)/2:y=h*0.72:box=1:boxborderw=12"
gerar() { # nome tamanho quadros segundos opções
  ffmpeg -v error -y -f lavfi -i "testsrc2=size=$2:rate=$3:duration=$4" \
    -f lavfi -i "sine=frequency=440:beep_factor=4:duration=$4" -vf "$hora" "${@:5}" "midia/$1"
}
# como um baixado do YouTube: 720p, quadro-chave só a cada 5 s
gerar baixado.mp4 1280x720 30 60 -c:v libx264 -preset veryfast -g 150 -keyint_min 150 -pix_fmt yuv420p -c:a aac
# como a gravação de tela do celular: alta, em pé, 60 quadros
gerar tela.mp4 1080x2400 60 10 -c:v libx264 -preset veryfast -pix_fmt yuv420p -c:a aac
# o outro formato em que o YouTube entrega
gerar baixado.webm 640x360 30 10 -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -c:a libopus
ls -la midia
