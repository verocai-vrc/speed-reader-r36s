#!/bin/bash
# Script sintético com a mesma estrutura do emulationstation.sh do ArkOS, só para os testes do gancho do leitor:
# teste do botão A no boot, ramo do menu de recuperação (BaRT) e, no "else", o laço que roda o EmulationStation.

export SDL_ASSERT="always_ignore"
botao="BTN_SOUTH"

evtest --query /dev/input/event2 EV_KEY $botao
if [ "$?" -eq "10" ]; then
  # menu de recuperação
  while true; do
    escolha=$(dialog --menu "Recuperação" 10 40 2 "1)" "EmulationStation" "2)" "Desligar" 2>&1 > /dev/tty1)
    case $escolha in
      "1)") exec /usr/bin/emulationstation/emulationstation.sh ;;
      "2)") sudo poweroff ;;
    esac
  done
else
  esdir="$(dirname $0)"
  while true; do
      rm -f /tmp/es-restart
      "$esdir/emulationstation" "$@"
      ret=$?
      [ -f /tmp/es-restart ] && continue
      break
  done
  exit $ret
fi
