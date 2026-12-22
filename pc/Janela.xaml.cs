using System;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace ConsolePC
{
    public partial class Janela : Window
    {
        readonly Host host = new Host();
        readonly DispatcherTimer relogio = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        bool ocupado, consultando;

        public Janela(bool acompanhar)
        {
            InitializeComponent();
            Mostrar(new Situacao());
            if (!acompanhar) return;
            relogio.Tick += async (s, e) => await Atualizar();
            Loaded += async (s, e) => { await Atualizar(); relogio.Start(); };
        }

        async Task Atualizar()
        {
            if (ocupado || consultando) return;
            consultando = true;
            try { var s = await Task.Run(() => host.Consultar()); if (!ocupado) Mostrar(s); }
            finally { consultando = false; }
        }

        internal void Mostrar(Situacao s)
        {
            var pareado = s.Aparelhos.Count > 0;
            Itens.Children.Clear();
            Item("Transmissão instalada", s.Responde, s.Responde ? "Vibepollo " + s.Versao : null);
            Item("Qualidade máxima", s.Ajustado, s.Ajustado ? "AV1, HDR de 1.600 nits" : null);
            Item("Steam", s.Steam, s.Steam ? "abre no Big Picture" : "instale a Steam");
            Item("iPhone", pareado, pareado ? "pareado" : null);

            Subtitulo.Text = !s.Pronto ? "Um clique instala e ajusta tudo para a sua placa e o seu iPhone."
                : pareado ? "Tudo pronto. Abra o Console no iPhone e jogue. Pode fechar esta janela."
                : "O PC está no máximo. Falta só parear o iPhone, uma vez.";
            BotaoPreparar.Visibility = s.Pronto ? Visibility.Collapsed : Visibility.Visible;
            PainelParear.Visibility = s.Pronto && !pareado ? Visibility.Visible : Visibility.Collapsed;
            Rodape.Visibility = s.Responde ? Visibility.Visible : Visibility.Collapsed;
            PainelSessao.Visibility = s.Sessao != null ? Visibility.Visible : Visibility.Collapsed;
            if (s.Sessao != null)
                TextoSessao.Text = $"{s.Sessao.Tela} a {s.Sessao.Quadros:0} quadros · {s.Sessao.Codec} · HDR {(s.Sessao.Hdr ? "ligado" : "desligado")}\n" +
                                   $"{s.Sessao.Mbps:0} Mbps · a placa leva {s.Sessao.Codificacao:0.0} ms por quadro";
        }

        void Item(string nome, bool ok, string detalhe)
        {
            var linha = new DockPanel { Margin = new Thickness(0, 9, 0, 9) };
            linha.Children.Add(new TextBlock
            {
                Text = ok ? "\uE73E" : "\uE739", FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"), Width = 28,
                VerticalAlignment = VerticalAlignment.Center, Foreground = new SolidColorBrush(ok ? Color.FromRgb(0x5C, 0x9E, 0xFF) : Color.FromRgb(0x5A, 0x66, 0x7E))
            });
            var d = new TextBlock { Text = detalhe ?? "", Foreground = new SolidColorBrush(Color.FromRgb(0x9F, 0xB0, 0xCC)), FontSize = 13, VerticalAlignment = VerticalAlignment.Center };
            DockPanel.SetDock(d, Dock.Right);
            linha.Children.Add(d);
            linha.Children.Add(new TextBlock { Text = nome, VerticalAlignment = VerticalAlignment.Center });
            Itens.Children.Add(linha);
        }

        async Task Fazer(Func<Action<string>, Task> tarefa, string feito)
        {
            if (ocupado) return;
            ocupado = true;
            BotaoPreparar.IsEnabled = BotaoParear.IsEnabled = Rodape.IsEnabled = false;
            Andamento.Visibility = Visibility.Visible;
            Dizer(null, false);
            var erro = false;
            var recado = feito;
            try { await Task.Run(() => tarefa(t => Dispatcher.Invoke(() => Dizer(t, false)))); }
            catch (Aviso a) { recado = a.Message; erro = true; }
            catch (Exception e) { recado = "Algo deu errado: " + e.Message; erro = true; }
            Andamento.Visibility = Visibility.Collapsed;
            BotaoPreparar.IsEnabled = Rodape.IsEnabled = true;
            ocupado = false;
            await Atualizar();
            CodigoMudou(null, null);
            Dizer(recado, erro);
        }

        void Dizer(string texto, bool erro)
        {
            Recado.Text = texto ?? "";
            Recado.Visibility = string.IsNullOrEmpty(texto) ? Visibility.Collapsed : Visibility.Visible;
            Recado.Foreground = new SolidColorBrush(erro ? Color.FromRgb(0xFF, 0xB0, 0x5C) : Color.FromRgb(0xC6, 0xD8, 0xF7));
        }

        bool Confirma(string texto) =>
            MessageBox.Show(this, texto, "Console", MessageBoxButton.YesNo, MessageBoxImage.Question) == MessageBoxResult.Yes;

        async void Preparar(object s, RoutedEventArgs e) => await Fazer(host.Preparar, null);

        async void Parear(object s, RoutedEventArgs e)
        {
            var codigo = Codigo.Text;
            await Fazer(_ => host.Parear(codigo), "Pareado. O iPhone já deve estar abrindo a Steam.");
            Codigo.Clear();
        }

        void CodigoMudou(object s, TextChangedEventArgs e)
        {
            if (BotaoParear != null) BotaoParear.IsEnabled = !ocupado && Codigo.Text.Length == 4 && Codigo.Text.All(char.IsDigit);
        }

        void CodigoTecla(object s, KeyEventArgs e) { if (e.Key == Key.Enter && BotaoParear.IsEnabled) Parear(s, e); }

        async void DevolverMonitor(object s, RoutedEventArgs e) => await Fazer(_ => host.DevolverMonitor(), "Pronto. O monitor deve ter voltado.");

        async void TrocarIphone(object s, RoutedEventArgs e)
        {
            if (Confirma("Esquecer o iPhone pareado? Será preciso digitar um código novo."))
                await Fazer(_ => host.EsquecerAparelhos(), null);
        }

        async void Remover(object s, RoutedEventArgs e)
        {
            if (Confirma("Abrir o desinstalador do Vibepollo? Sem ele, o iPhone não conecta mais."))
                await Fazer(_ => host.Remover(), null);
        }
    }
}
