using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.ServiceProcess;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Microsoft.Win32;

namespace ConsolePC
{
    /// <summary>Erro com texto pronto para mostrar na tela.</summary>
    class Aviso : Exception { public Aviso(string texto) : base(texto) { } }

    class Sessao
    {
        public string Tela, Codec;
        public double Quadros, Mbps, Codificacao;
        public bool Hdr;
    }

    class Situacao
    {
        public bool Instalado, Responde, Ajustado, Steam, BigPicture, TelaVirtual;
        public string Versao = "";
        public List<string> Aparelhos = new List<string>();
        public Sessao Sessao;
        public bool Pronto => Responde && Ajustado && BigPicture;
    }

    /// <summary>Instala, configura e consulta o Vibepollo, que é quem transmite.</summary>
    class Host
    {
        // Versão fixa e conferida. Trocar as três linhas juntas.
        public const string Versao = "2.18.9";
        const string Endereco = "https://github.com/Nonary/Vibepollo/releases/download/2.18.9/VibepolloSetup-v2.18.9.exe";
        const string Sha256 = "cc840f867ed4b4462f10d12a5572e8a17748e75aefd495b5af54951a81278bed";

        const string Servico = "ApolloService"; // nome herdado do Apollo
        const string Usuario = "console";
        const string Api = "https://localhost:47990";

        static readonly string Pasta = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ConsolePC");
        static readonly string ArquivoAcesso = Path.Combine(Pasta, "acesso.bin");

        /// <summary>Os ajustes de qualidade máxima, para a RX 9070 XT e o iPhone 18 Pro Max.</summary>
        internal static Dictionary<string, object> Ajustes(bool amd)
        {
            var a = new Dictionary<string, object>
            {
                ["virtual_display_mode"] = "per_client",      // tela virtual do tamanho que o iPhone pedir
                ["virtual_display_layout"] = "exclusive",     // só ela ligada durante o jogo
                ["rtx_hdr_peak_brightness"] = "1600",         // pico de HDR informado pela tela virtual
                ["dd_hdr_option"] = "auto",
                ["av1_mode"] = "0",                           // AV1 e HEVC de 10 bits conforme a placa
                ["hevc_mode"] = "0",
                ["max_bitrate"] = "0",                        // aceita os 150 Mbps que o iPhone pede
                ["gamepad"] = "auto",
                ["enable_discovery"] = "enabled",
                ["notify_pre_releases"] = "disabled",
                ["update_check_interval"] = "0",              // versão fixa
                ["locale"] = "pt_BR",
            };
            if (amd)
            {
                a["amd_usage"] = "ultralowlatency";
                a["amd_quality"] = "quality";
                a["amd_rc"] = "vbr_latency";
                a["amd_vbaq"] = "enabled";
                a["amd_preanalysis"] = "disabled";            // ligada, soma atraso
            }
            return a;
        }

        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        readonly HttpClient http;
        string senha;

        public Host()
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)12288;
            var h = new HttpClientHandler
            {
                UseCookies = false,
                UseProxy = false,
                // O Vibepollo cria o próprio certificado. Só vale para este PC.
                ServerCertificateCustomValidationCallback = (m, c, ch, e) => m.RequestUri.IsLoopback
            };
            http = new HttpClient(h) { Timeout = TimeSpan.FromSeconds(40) };
            senha = LerSenha();
        }

        // ---------- Situação ----------

        public async Task<Situacao> Consultar()
        {
            var s = new Situacao { Instalado = PastaInstalada() != null, Steam = TemSteam() };
            if (!s.Instalado || senha == null) return s;
            try
            {
                var meta = await Pedir("GET", "/api/metadata");
                s.Responde = true;
                s.Versao = Texto(meta, "version");
                s.TelaVirtual = Texto(Obj(meta, "virtual_display_driver"), "status") == "ready"
                    || Texto(Obj(meta, "virtual_display_driver"), "status_code") == "0";
                var cfg = await Pedir("GET", "/api/config");
                s.Ajustado = Ajustes(Sim(meta, "has_amd_gpu")).All(p => Igual(Texto(cfg, p.Key), (string)p.Value));
                var apps = await Pedir("GET", "/api/apps");
                s.BigPicture = Lista(apps, "apps").Any(a =>
                    Texto(a, "name").IndexOf("big picture", StringComparison.OrdinalIgnoreCase) >= 0);
                var clientes = await Pedir("GET", "/api/clients/list");
                s.Aparelhos = Lista(clientes, "named_certs").Select(c => Texto(c, "name")).ToList();
                var ativas = Lista(await Pedir("GET", "/api/history/sessions/active"), "sessions").FirstOrDefault();
                if (ativas != null)
                    s.Sessao = new Sessao
                    {
                        Tela = Texto(ativas, "width") + " × " + Texto(ativas, "height"),
                        Codec = Texto(ativas, "codec").ToUpperInvariant(),
                        Hdr = Sim(ativas, "hdr"),
                        Quadros = Num(ativas, "actual_fps"),
                        Mbps = Num(ativas, "actual_bitrate_kbps") / 1000,
                        Codificacao = Num(ativas, "encode_latency_ms")
                    };
            }
            catch (Exception e) when (!(e is Aviso)) { Debug.WriteLine(e); }
            catch (Aviso) { }
            return s;
        }

        // ---------- Preparar ----------

        public async Task Preparar(Action<string> passo)
        {
            if (Existe("SunshineService"))
                throw new Aviso("O Sunshine está instalado e usa as mesmas portas. Desinstale-o em Configurações, Aplicativos, e tente de novo.");

            if (PastaInstalada() == null)
            {
                passo("Baixando o Vibepollo " + Versao);
                var arquivo = await Baixar(passo);
                passo("Instalando. A tela pode piscar");
                var codigo = await Rodar(arquivo, "/qn /norestart", 15);
                try { File.Delete(arquivo); } catch { }
                if (codigo != 0 && codigo != 3010)
                    throw new Aviso("A instalação do Vibepollo falhou, código " + codigo + ". Reinicie o PC e tente de novo.");
                reiniciar = codigo == 3010;
            }
            else if (!VersaoInstalada().Contains(Versao))
                throw new Aviso("Já existe outra versão do Apollo ou do Vibepollo neste PC. Desinstale em Configurações, Aplicativos, e clique de novo.");
            passo("Ligando o Vibepollo");
            Ligar(Servico);
            await EsperarApi();

            passo("Criando o acesso");
            await GarantirAcesso();

            passo("Aplicando a qualidade máxima");
            var meta = await Pedir("GET", "/api/metadata");
            await Pedir("PATCH", "/api/config", Ajustes(Sim(meta, "has_amd_gpu")));

            passo("Guardando a configuração do seu monitor");
            try { await Pedir("POST", "/api/display/export_golden", new Dictionary<string, object>()); }
            catch { } // sem esse retrato, o Vibepollo usa o do começo de cada sessão

            if (reiniciar) throw new Aviso("Tudo instalado. Reinicie o PC uma vez para os drivers entrarem em uso.");
        }
        bool reiniciar;

        async Task<string> Baixar(Action<string> passo)
        {
            var destino = Path.Combine(Path.GetTempPath(), "ConsolePC-" + Guid.NewGuid().ToString("N") + ".exe");
            using (var web = new HttpClient { Timeout = TimeSpan.FromMinutes(20) })
            using (var r = await web.GetAsync(Endereco, HttpCompletionOption.ResponseHeadersRead))
            {
                if (!r.IsSuccessStatusCode) throw new Aviso("Não consegui baixar o Vibepollo. Confira a internet e tente de novo.");
                var total = r.Content.Headers.ContentLength ?? 0;
                using (var de = await r.Content.ReadAsStreamAsync())
                using (var para = File.Create(destino))
                {
                    var b = new byte[1 << 17]; long lido = 0; int n, antes = -1;
                    while ((n = await de.ReadAsync(b, 0, b.Length)) > 0)
                    {
                        await para.WriteAsync(b, 0, n); lido += n;
                        var pct = total > 0 ? (int)(lido * 100 / total) : 0;
                        if (pct != antes) { antes = pct; passo("Baixando o Vibepollo " + Versao + ": " + pct + "%"); }
                    }
                }
            }
            string soma;
            using (var sha = SHA256.Create())
            using (var f = File.OpenRead(destino))
                soma = BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").ToLowerInvariant();
            if (soma != Sha256)
            {
                File.Delete(destino);
                throw new Aviso("O arquivo baixado não é o esperado e foi apagado. Tente de novo mais tarde.");
            }
            return destino;
        }

        async Task GarantirAcesso()
        {
            if (senha != null && await Entra()) return;
            var nova = NovaSenha();
            // Instalação nova: ainda não existe usuário, então a própria API cria.
            try
            {
                await Pedir("POST", "/api/password", new Dictionary<string, object>
                {
                    ["currentUsername"] = "", ["currentPassword"] = "",
                    ["newUsername"] = Usuario, ["newPassword"] = nova, ["confirmNewPassword"] = nova
                }, false);
                GuardarSenha(nova);
                if (await Entra()) return;
            }
            catch (Exception) { }
            // Já havia um usuário: troca pelo comando do próprio Vibepollo.
            var exe = Path.Combine(PastaInstalada(), "sunshine.exe");
            Desligar(Servico);
            await Rodar(exe, "--creds " + Usuario + " " + nova, 2);
            Ligar(Servico);
            await EsperarApi();
            GuardarSenha(nova);
            if (!await Entra()) throw new Aviso("O Vibepollo não aceitou o acesso novo. Reinicie o PC e tente de novo.");
        }

        async Task<bool> Entra()
        {
            try { await Pedir("GET", "/api/config"); return true; } catch { return false; }
        }

        async Task EsperarApi()
        {
            for (var i = 0; i < 60; i++)
            {
                try { using (await http.GetAsync(Api + "/")) return; } catch { }
                await Task.Delay(1000);
            }
            throw new Aviso("O Vibepollo não ligou. Reinicie o PC e tente de novo.");
        }

        // ---------- iPhone ----------

        public async Task Parear(string codigo)
        {
            var antes = (await Consultar()).Aparelhos.Count;
            var r = await Pedir("POST", "/api/pin", new Dictionary<string, object> { ["pin"] = codigo, ["name"] = "iPhone" });
            if (!Sim(r, "status"))
                throw new Aviso("Nenhum iPhone está esperando esse código. Abra o Console no iPhone, escolha este PC e digite o código que aparecer.");
            for (var i = 0; i < 20; i++)
            {
                if ((await Consultar()).Aparelhos.Count > antes) return;
                await Task.Delay(500);
            }
            throw new Aviso("O código não bateu. Tente de novo no iPhone.");
        }

        public async Task EsquecerAparelhos() => await Pedir("POST", "/api/clients/unpair-all", new Dictionary<string, object>());

        /// <summary>Encerra a transmissão e devolve o monitor.</summary>
        public async Task DevolverMonitor()
        {
            try { await Pedir("POST", "/api/apps/close", new Dictionary<string, object>()); } catch { }
            await Pedir("POST", "/api/display/terminate_virtual", new Dictionary<string, object>());
        }

        public Task Remover()
        {
            var exe = Desinstalador();
            if (exe == null) throw new Aviso("Remova o Vibepollo em Configurações, Aplicativos.");
            Process.Start(new ProcessStartInfo(exe) { UseShellExecute = true });
            return Task.CompletedTask;
        }

        // ---------- Windows ----------

        static string PastaInstalada()
        {
            using (var k = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)
                .OpenSubKey(@"SYSTEM\CurrentControlSet\Services\" + Servico))
            {
                var caminho = k?.GetValue("ImagePath") as string;
                if (string.IsNullOrEmpty(caminho)) return null;
                caminho = Environment.ExpandEnvironmentVariables(caminho);
                var fim = caminho.IndexOf(".exe", StringComparison.OrdinalIgnoreCase);
                if (fim < 0) return null;
                // ...\Apollo\tools\sunshinesvc.exe
                var pasta = Path.GetDirectoryName(Path.GetDirectoryName(caminho.Substring(0, fim + 4).Trim('"', ' ')));
                return pasta != null && File.Exists(Path.Combine(pasta, "sunshine.exe")) ? pasta : null;
            }
        }

        internal static string VersaoInstalada()
        {
            // O texto traz a versão exata; os números do arquivo não.
            return FileVersionInfo.GetVersionInfo(Path.Combine(PastaInstalada(), "sunshine.exe")).ProductVersion ?? "";
        }

        internal static string Desinstalador() =>
            Directory.GetFiles(PastaInstalada(), "uninstall.exe", SearchOption.AllDirectories).FirstOrDefault();

        static bool TemSteam()
        {
            using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Valve\Steam"))
                if (k?.GetValue("SteamExe") is string s && File.Exists(s)) return true;
            using (var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\WOW6432Node\Valve\Steam"))
                return k?.GetValue("InstallPath") is string p && File.Exists(Path.Combine(p, "steam.exe"));
        }

        static bool Existe(string nome) => ServiceController.GetServices().Any(s => s.ServiceName == nome);

        static void Ligar(string nome)
        {
            using (var s = new ServiceController(nome))
            {
                if (s.Status == ServiceControllerStatus.Running) return;
                if (s.Status != ServiceControllerStatus.StartPending) s.Start();
                s.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(60));
            }
        }

        static void Desligar(string nome)
        {
            using (var s = new ServiceController(nome))
            {
                if (s.Status == ServiceControllerStatus.Stopped) return;
                s.Stop();
                s.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(60));
            }
        }

        static Task<int> Rodar(string exe, string args, int minutos) => Task.Run(() =>
        {
            using (var p = Process.Start(new ProcessStartInfo(exe, args) { UseShellExecute = false, CreateNoWindow = true }))
            {
                if (p.WaitForExit(minutos * 60000)) return p.ExitCode;
                throw new Aviso("Demorou demais. Reinicie o PC e tente de novo.");
            }
        });

        // ---------- Senha: aleatória, guardada criptografada pelo Windows ----------

        static string NovaSenha()
        {
            var b = new byte[24];
            using (var r = RandomNumberGenerator.Create()) r.GetBytes(b);
            return BitConverter.ToString(b).Replace("-", "").ToLowerInvariant();
        }

        void GuardarSenha(string nova)
        {
            Directory.CreateDirectory(Pasta);
            File.WriteAllBytes(ArquivoAcesso, ProtectedData.Protect(Encoding.UTF8.GetBytes(nova), null, DataProtectionScope.CurrentUser));
            senha = nova;
        }

        static string LerSenha()
        {
            try { return Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(ArquivoAcesso), null, DataProtectionScope.CurrentUser)); }
            catch { return null; }
        }

        // ---------- API ----------

        public async Task<Dictionary<string, object>> Pedir(string metodo, string caminho, object corpo = null, bool comSenha = true)
        {
            using (var m = new HttpRequestMessage(new HttpMethod(metodo), Api + caminho))
            {
                if (comSenha)
                    m.Headers.TryAddWithoutValidation("Authorization",
                        "Basic " + Convert.ToBase64String(Encoding.UTF8.GetBytes(Usuario + ":" + senha)));
                if (corpo != null) m.Content = new StringContent(json.Serialize(corpo), Encoding.UTF8, "application/json");
                using (var r = await http.SendAsync(m))
                {
                    var texto = await r.Content.ReadAsStringAsync();
                    if (!r.IsSuccessStatusCode)
                        throw new Aviso("O Vibepollo recusou um pedido, código " + (int)r.StatusCode + " em " + caminho + ".");
                    return json.DeserializeObject(texto) as Dictionary<string, object> ?? new Dictionary<string, object>();
                }
            }
        }

        static bool Igual(string a, string b)
        {
            string N(string x) => x == "true" ? "enabled" : x == "false" ? "disabled" : x;
            return N(a.ToLowerInvariant()) == N(b.ToLowerInvariant());
        }
        static object Valor(Dictionary<string, object> o, string k) => o != null && o.TryGetValue(k, out var v) ? v : null;
        static string Texto(Dictionary<string, object> o, string k) => Convert.ToString(Valor(o, k), System.Globalization.CultureInfo.InvariantCulture) ?? "";
        static double Num(Dictionary<string, object> o, string k) { try { return Convert.ToDouble(Valor(o, k), System.Globalization.CultureInfo.InvariantCulture); } catch { return 0; } }
        static bool Sim(Dictionary<string, object> o, string k) { var v = Valor(o, k); return v is bool b ? b : Convert.ToString(v) == "true"; }
        static Dictionary<string, object> Obj(Dictionary<string, object> o, string k) => Valor(o, k) as Dictionary<string, object>;
        static IEnumerable<Dictionary<string, object>> Lista(Dictionary<string, object> o, string k) =>
            (Valor(o, k) as object[] ?? new object[0]).OfType<Dictionary<string, object>>();
    }
}
