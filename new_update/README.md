# Portal de Visitantes (captive portal UniFi)

Conversão do antigo IIS (`index.html`, `authorize.ashx`, `web.config`) para Ubuntu.

## Instalação

```bash
sudo mkdir -p /visitantes && sudo cp app.py index.html requirements.txt /visitantes/
cd /visitantes && sudo python3 -m venv venv && sudo ./venv/bin/pip install -r requirements.txt
sudo cp portal-visitantes.service /etc/systemd/system/
sudo nano /etc/systemd/system/portal-visitantes.service   # IP, usuario e senha do UniFi
sudo systemctl daemon-reload && sudo systemctl enable --now portal-visitantes
```

## IP secundário (netplan)

O servidor fica na rede principal (192.168.1.0/24) na placa `enp3s0`. O portal de visitantes usa um
**segundo IP** nessa mesma rede: `192.168.1.61`. Os visitantes (rede 192.168.50.x) chegam até ele pelo
roteador, liberado no UniFi por *Pre-Authorization Access*.

```bash
cat > /etc/netplan/60-visitantes.yaml <<'EOT'
network:
  version: 2
  ethernets:
    enp3s0:
      addresses:
        - 192.168.1.61/24
EOT
chmod 600 /etc/netplan/60-visitantes.yaml
netplan try      # confirme com Enter; volta sozinho se perder a conexão
ip a show enp3s0 # devem aparecer os dois IPs
```

Reserve o `192.168.1.61` no UniFi (cliente com IP fixo) para que o DHCP nunca o entregue a outro aparelho.

## Firewall (ufw)

A liberação no UniFi vale para o IP inteiro, então restrinja no servidor: da rede de visitantes só a porta 80.

```bash
sudo ufw status numbered
sudo ufw allow from 192.168.50.0/24 to 192.168.1.61 port 80 proto tcp
sudo ufw deny from 192.168.50.0/24
```

(O SSH e o resto continuam liberados só para a rede principal. O portal de pedidos escuta apenas em 127.0.0.1.)

## UniFi

- Hotspot / Portal de convidados: portal externo = `http://192.168.1.61/`
- Pre-Authorization Access: adicionar `192.168.1.61`
- Se o firewall for por zonas: regra Convidados → `192.168.1.61`, porta 80.

## Testes

```bash
curl -i http://192.168.1.61/                     # deve devolver a página (200)
curl -s -X POST http://192.168.1.61/authorize -H 'Content-Type: application/json' \
     -d '{"mac":"aa:bb:cc:dd:ee:ff","nome":"Teste","setor":"Externo"}'
journalctl -u portal-visitantes -n 30 --no-pager
```

No UniFi (Hotspot / Portal de Convidados), a URL do portal externo continua sendo o IP secundário.

## Segurança

Use na controladora uma conta local só para isto, com o mínimo de permissão, e **nunca** coloque a senha em arquivos versionados.
