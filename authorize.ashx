<%@ WebHandler Language="C#" Class="Authorize" %>

using System;
using System.IO;
using System.Net;
using System.Text;
using System.Web;
using System.Web.Script.Serialization;
using System.Collections.Generic;
using System.Diagnostics;
using System.Text.RegularExpressions;

public class Authorize : IHttpHandler
{
    private const string UNIFI_BASE_URL  = "";
    private const string API_UNIFI = ""
    private const string UNIFI_SITE_ID   = ""; 
    private const int    TEMPO_MINUTOS   = 60;
    private const string CURL_PATH       = @"";
    private const string TEMP_DIR        = @"C:";

    public void ProcessRequest(HttpContext context)
    {
        context.Response.ContentType = "application/json";
        context.Response.Headers.Add("Access-Control-Allow-Origin", "*");

        if (context.Request.HttpMethod != "POST")
        {
            Responder(context, false, "Metodo nao permitido.");
            return;
        }

        string body;
        using (var reader = new StreamReader(context.Request.InputStream, Encoding.UTF8))
            body = reader.ReadToEnd();

        var serializer = new JavaScriptSerializer();
        Dictionary<string, object> payload;
        try { payload = serializer.Deserialize<Dictionary<string, object>>(body); }
        catch { Responder(context, false, "JSON invalido recebido no servidor."); return; }

        if (payload == null || !payload.ContainsKey("mac"))
        { Responder(context, false, "MAC address nao encontrado no payload."); return; }

        string macRaw = payload["mac"] != null ? payload["mac"].ToString() : "";
        if (string.IsNullOrEmpty(macRaw))
        { Responder(context, false, "MAC address veio vazio da pagina web."); return; }

        // Limpeza e formatação rígida do MAC do Cliente
        string cleanMac = Regex.Replace(macRaw.ToLower(), "[^a-f0-9]", "");
        if (cleanMac.Length != 12)
        {
            Responder(context, false, "MAC address invalido: " + macRaw);
            return;
        }
        
        MatchCollection matches = Regex.Matches(cleanMac, ".{2}");
        string[] macParts = new string[matches.Count];
        for (int i = 0; i < matches.Count; i++) macParts[i] = matches[i].Value;
        string mac = string.Join(":", macParts);

        string reqId = Guid.NewGuid().ToString("N");
        string cookieFile   = TEMP_DIR + "cookie_" + reqId + ".txt";
        string headersFile  = TEMP_DIR + "headers_" + reqId + ".txt";

        try
        {
            // 1. Autenticação no UniFi OS (Enviando o JSON direto na linha de comando, sem criar arquivo)
            string loginArgs = "-k -s -X POST -H \"Content-Type: application/json\" -c \"" + cookieFile + "\" -d \"" + loginJson + "\" -D \"" + headersFile + "\" " + UNIFI_BASE_URL + "/api/auth/login";
            
            RunProcess(CURL_PATH, loginArgs);

            // 2. Captura do Token CSRF
            string csrfToken = "";
            if (File.Exists(headersFile))
            {
                foreach (string line in File.ReadAllLines(headersFile))
                {
                    if (line.ToLower().Trim().StartsWith("x-csrf-token:"))
                    {
                        csrfToken = line.Substring(line.IndexOf(":") + 1).Trim();
                        break;
                    }
                }
            }

            if (string.IsNullOrEmpty(csrfToken))
            { 
                Responder(context, false, "CSRF token nao obtido da controladora."); 
                return; 
            }

            // 3. Autorização (Enviando o JSON em linha de comando direta - Imita perfeitamente o CMD puro)
            string authJson = "{\\\"cmd\\\":\\\"authorize-guest\\\",\\\"mac\\\":\\\"" + mac + "\\\",\\\"minutes\\\":" + TEMPO_MINUTOS + "}";
            string urlAlvo = UNIFI_BASE_URL + "/proxy/network/api/s/" + UNIFI_SITE_ID + "/cmd/stamgr";
            
            string authArgs = "-k -s -X POST -H \"Content-Type: application/json\" -H \"X-Csrf-Token: " + csrfToken + "\" -H \"X-Requested-With: XMLHttpRequest\" -b \"" + cookieFile + "\" -d \"" + authJson + "\" " + urlAlvo;
            
            string result = RunProcess(CURL_PATH, authArgs);

            // 4. Validação do resultado
            if (result.Contains("\"rc\":\"ok\"") || result.Contains("\"success\":true"))
            {
                Responder(context, true, "Acesso liberado com sucesso.");
            }
            else
            {
                Responder(context, false, "Retorno do UniFi: " + result + " | MAC tratado: [" + mac + "]");
            }
        }
        catch (Exception ex)
        {
            Responder(context, false, "Erro interno: " + ex.Message);
        }
        finally
        {
            // Limpa apenas os arquivos de sessão essenciais
            LimparArquivosTemporarios(cookieFile, headersFile);
        }
    }

    private string RunProcess(string exe, string args)
    {
        var psi = new ProcessStartInfo();
        psi.FileName = exe;
        psi.Arguments = args;
        psi.UseShellExecute = false;
        psi.RedirectStandardOutput = true;
        psi.RedirectStandardError = true;
        psi.CreateNoWindow = true;

        using (Process proc = Process.Start(psi))
        {
            string output = proc.StandardOutput.ReadToEnd();
            proc.WaitForExit();
            return output;
        }
    }

    private string EscapeJson(string s)
    {
        return s.Replace("\\", "\\\\").Replace("\"", "\\\"");
    }

    private void Responder(HttpContext context, bool sucesso, string mensagem)
    {
        var serializer = new JavaScriptSerializer();
        context.Response.Write(serializer.Serialize(new { success = sucesso, message = mensagem }));
    }

    private void LimparArquivosTemporarios(params string[] caminhos)
    {
        foreach (string caminho in caminhos)
        {
            try { if (File.Exists(caminho)) File.Delete(caminho); } catch { }
        }
    }

    public bool IsReusable { get { return false; } }
}