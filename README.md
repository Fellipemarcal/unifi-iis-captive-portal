# UniFi OS IIS Captive Portal 🚀

[![Platform](https://img.shields.io/badge/Platform-Windows%20Server%20%7C%20IIS-blue)](https://learn.microsoft.com/iis)
[![Language](https://img.shields.io/badge/Language-C%23%20%7C%20.NET-purple)](https://learn.microsoft.com/dotnet/csharp/)
[![Integration](https://img.shields.io/badge/Integration-Ubiquiti%20UniFi%20API-red)](https://ui.com/)

Uma solução de **Portal Cativo (Captive Portal) Externo** de alta performance, totalmente assíncrona e segura, desenvolvida em C# (.NET) para integrar o servidor web **IIS (Internet Information Services)** com as APIs modernas das controladoras **Ubiquiti UniFi OS** (v7/v8).

Este projeto foi desenhado de raiz para substituir integrações legadas ou baseadas em subprocessos (como chamadas de sistema via `curl.exe`), eliminando gargalos de concorrência, fugas de memória e problemas de concorrência no Windows Server.

---

## 💎 Diferenciais Técnicos & Engenharia

* **Processamento 100% em Memória:** Autenticação, gestão de cookies de sessão e validação de tokens CSRF feitos diretamente na memória RAM através da classe `HttpClient`. Zero escrita em disco (I/O) desnecessária.
* **Modelo Assíncrono Não-Bloqueante:** Implementação baseada em `HttpTaskAsyncHandler`, permitindo que o IIS despache centenas de requisições simultâneas com um consumo de CPU inferior a 1%.
* **Arquitetura Baseada em Back-End Seguro:** As credenciais administrativas da API da controladora ficam estritamente isoladas no servidor. O dispositivo do visitante interage apenas com uma "caixa-preta" (endpoint `.ashx`), garantindo risco zero de exposição de dados da infraestrutura.
* **Sanitização Automatizada de MAC:** Algoritmo interno que trata e normaliza o endereço físico (`MAC Address`) enviado por diferentes sistemas operativos móveis (Android, iOS, Windows), prevenindo falhas de sintaxe na API do UniFi.

---

## 📂 Arquitetura de Ficheiros

* **`index.html`**: Interface de utilizador (UI) responsiva e limpa. Recolhe de forma intuitiva os dados do visitante (Nome, Setor, etc.).
* **`authorize.ashx`**: O motor C# (.NET Core / Framework). Centraliza o fluxo de autenticação de duas etapas na API do UniFi (Login -> Autorização do Dispositivo).
* **`web.config`**: Ficheiro de configuração do IIS que estabelece as regras de execução do Handler e parâmetros de segurança do ambiente.

---

