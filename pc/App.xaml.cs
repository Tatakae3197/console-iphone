using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace ConsolePC
{
    public partial class App : Application
    {
        static Mutex unico;

        void Iniciar(object sender, StartupEventArgs e)
        {
            // "--teste pasta": usado só no GitHub. Prepara de verdade e anota o resultado.
            if (e.Args.Length == 2 && e.Args[0] == "--teste") { Teste(e.Args[1]); return; }
            unico = new Mutex(true, "ConsolePC", out var primeiro);
            if (!primeiro) { Shutdown(); return; }
            new Janela(true).Show();
        }

        async void Teste(string pasta)
        {
            Directory.CreateDirectory(pasta);
            var log = Path.Combine(pasta, "resultado.txt");
            void Anotar(string t) => File.AppendAllText(log, DateTime.Now.ToString("HH:mm:ss ") + t + Environment.NewLine);
            var codigo = 0;
            var janela = new Janela(false) { Left = 0, Top = 0 };
            janela.Show();
            try
            {
                janela.Mostrar(new Situacao { Steam = true }); Foto(janela, Path.Combine(pasta, "1-antes.png"));
                var host = new Host();
                try { await host.Preparar(t => { if (!t.EndsWith("%")) Anotar(t); }); } catch (Aviso a) { Anotar("AVISO: " + a.Message); }
                var s = await host.Consultar();
                Anotar($"instalado={s.Instalado} responde={s.Responde} versao={s.Versao} ajustado={s.Ajustado} bigpicture={s.BigPicture} telavirtual={s.TelaVirtual} aparelhos={s.Aparelhos.Count}");
                var cfg = await host.Pedir("GET", "/api/config");
                Anotar("config: " + string.Join(", ", cfg.Where(p => p.Key.StartsWith("amd_") || p.Key.StartsWith("virtual_") || p.Key.Contains("peak") || p.Key == "locale").Select(p => p.Key + "=" + p.Value)));
                Anotar("versao do arquivo=" + Host.VersaoInstalada() + " desinstalador=" + (Host.Desinstalador() != null));
                // Este Windows não tem placa AMD: confere ao menos que os ajustes dela são aceitos e gravados.
                await host.Pedir("PATCH", "/api/config", Host.Ajustes(true));
                cfg = await host.Pedir("GET", "/api/config");
                Anotar("amd: " + string.Join(", ", cfg.Where(p => p.Key.StartsWith("amd_")).Select(p => p.Key + "=" + p.Value)));
                try { await host.Parear("1234"); Anotar("ERRO: pareou sem iPhone"); codigo = 1; } catch (Aviso a) { Anotar("parear sem iPhone: " + a.Message); }
                await host.Preparar(Anotar); Anotar("segunda vez sem reinstalar: ok");
                if (!s.Responde || !s.Ajustado || !s.BigPicture) codigo = 1;
                s.Steam = true; janela.Mostrar(s); Foto(janela, Path.Combine(pasta, "2-parear.png"));
                s.TelaVirtual = true; s.Aparelhos.Add("iPhone"); janela.Mostrar(s); Foto(janela, Path.Combine(pasta, "3-pronto.png"));
                s.Sessao = new Sessao { Tela = "2868 × 1320", Codec = "AV1", Hdr = true, Quadros = 119.8, Mbps = 142, Codificacao = 3.4 };
                janela.Mostrar(s); Foto(janela, Path.Combine(pasta, "4-jogando.png"));
            }
            catch (Exception x) { Anotar("ERRO: " + x); codigo = 1; }
            Shutdown(codigo);
        }

        static void Foto(Window w, string arquivo)
        {
            w.UpdateLayout();
            var c = (FrameworkElement)w.Content;
            var b = new RenderTargetBitmap((int)(c.ActualWidth * 1.5), (int)(c.ActualHeight * 1.5), 144, 144, PixelFormats.Pbgra32);
            b.Render(c);
            var p = new PngBitmapEncoder(); p.Frames.Add(BitmapFrame.Create(b));
            using (var f = File.Create(arquivo)) p.Save(f);
        }
    }
}
