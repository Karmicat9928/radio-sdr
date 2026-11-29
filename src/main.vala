/* Petite radio SDR (RTL2832U) en Vala + GTK4/libadwaita.
 *
 * Le démodulateur est `rtl_fm` ; l'audio est envoyé vers PipeWire/PulseAudio
 * via `pacat`. Le volume et le vumètre sont gérés dans le programme. */

const string ID_APPLICATION = "fr.karmicatosaurus.RadioSDR";

public class ApplicationRadio: Adw.Application {
    public ApplicationRadio () {
        Object (application_id: ID_APPLICATION);
    }
    
    protected override void activate () {
        var fenetre = active_window ?? new FenetreRadio (this);
        fenetre.present ();
    }
}

int main (string[] args) {
    Posix.signal (Posix.Signal.PIPE, Posix.SIG_IGN);
    return new ApplicationRadio ().run (args);
}
