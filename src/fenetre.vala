/* Comportement de la fenêtre GTK4 / libadwaita de Radio SDR. */

const uint DELAI_RELANCE_MS = 400;

const string ONGLET_RADIO = "radio";
const string ONGLET_FAVORIS = "favoris";

struct EtatLecture {
    unowned string texte;
    unowned string icone;
    unowned string libelle;
    unowned string style;

    public static EtatLecture pour (bool en_ecoute) {
        if (en_ecoute) {
            return { "À l'écoute", "media-playback-stop-symbolic", "Arrêter", "destructive-action" };
        }
        return { "Arrêté", "media-playback-start-symbolic", "Écouter", "suggested-action" };
    }
}

string formater_frequence (double frequence) {
    return formater_ascii ("%.4f", frequence).replace (".", ",") + " MHz";
}

double arrondir (double valeur, int decimales) {
    double facteur = Math.pow (10, decimales);
    return Math.round (valeur * facteur) / facteur;
}

delegate void RappelBouton ();

Gtk.Button bouton_icone (string icone, string info_bulle, owned RappelBouton rappel) {
    var bouton = new Gtk.Button.from_icon_name (icone) {
        tooltip_text = info_bulle,
        valign = Gtk.Align.CENTER,
        css_classes = { "flat" },
    };
    bouton.clicked.connect (() => rappel ());
    return bouton;
}

[GtkTemplate (ui = "/fr/karmicatosaurus/RadioSDR/fenetre.ui")]
public class FenetreRadio : Adw.ApplicationWindow {
    // Widgets décrits dans fenetre.blp (attribut = id Blueprint)
    [GtkChild] private unowned Adw.ToastOverlay notifications;
    [GtkChild] private unowned Adw.ViewStack onglets;
    [GtkChild] private unowned Gtk.Label etiquette_frequence;
    [GtkChild] private unowned Gtk.Label etiquette_etat;
    [GtkChild] private unowned Gtk.LevelBar vumetre;
    [GtkChild] private unowned Gtk.Button bouton_lecture;
    [GtkChild] private unowned Adw.ButtonContent contenu_lecture;
    [GtkChild] private unowned Adw.SpinRow ligne_frequence;
    [GtkChild] private unowned Adw.ComboRow ligne_mode;
    [GtkChild] private unowned Adw.SwitchRow ligne_gain_auto;
    [GtkChild] private unowned Adw.SpinRow ligne_gain;
    [GtkChild] private unowned Adw.SpinRow ligne_squelch;
    [GtkChild] private unowned Adw.SpinRow ligne_ppm;
    [GtkChild] private unowned Gtk.Scale curseur_volume;
    [GtkChild] private unowned Adw.PreferencesGroup groupe_favoris;

    private Config config;
    private Recepteur recepteur;
    private Gtk.Widget[] ligne_favoris = {};
    private bool en_ecoute = false;
    private uint id_relance = 0;

    public FenetreRadio (Adw.Application application) {
        Object (application: application);
        config = charger_config ();
        recepteur = new Recepteur ();
        recepteur.niveau.connect (sur_niveau);
        recepteur.erreur.connect (sur_erreur);

        var libelles = new Gtk.StringList (null);
        foreach (var mode in Mode.tous ()) {
            libelles.append (mode.libelle);
        }
        ligne_mode.model = libelles;
        ligne_mode.selected = config.mode;
        ligne_frequence.value = config.frequence;
        ligne_gain_auto.active = config.gain_auto;
        ligne_gain.value = config.gain;
        ligne_squelch.value = config.squelch;
        ligne_ppm.value = config.ppm;
        curseur_volume.set_value (config.volume);
        recepteur.volume = config.volume;

        reconstruire_favoris ();
        actualiser_ui ();
    }

    private Adw.EntryRow creer_ligne_favori (Favori favori) {
        var ligne = new Adw.EntryRow () {
            title = "%s . %s".printf (formater_frequence (favori.frequence),
                                      Mode.tous ()[favori.mode].libelle),
            text = favori.nom,
            show_apply_button = true,
        };
        ligne.apply.connect ((l) => sur_renommage_favori (l, favori));
        ligne.add_suffix (bouton_icone ("media-playback-start-symbolic", "Écouter",
                                        () => sur_accord_favori (favori)));
        ligne.add_suffix (bouton_icone ("user-trash-symbolic", "Supprimer",
                                        () => sur_suppression_favori (favori)));
        return ligne;
    }

    private void reconstruire_favoris () {
        foreach (var ligne in ligne_favoris) {
            groupe_favoris.remove (ligne);
        }
        ligne_favoris = {};
        foreach (var favori in config.favoris) {
            ligne_favoris += creer_ligne_favori (favori);
        }
        if (ligne_favoris.length == 0) {
            ligne_favoris += new Adw.ActionRow () {
                title = "Aucun favori",
                subtitle = "Utilisez + pour enregistrer la fréquence actuelle",
            };
        }
        foreach (var ligne in ligne_favoris) {
            groupe_favoris.add (ligne);
        }
    }

    private void lire_reglages () {
        config.frequence = arrondir (ligne_frequence.value, 4);
        config.mode = (int) ligne_mode.selected;
        config.gain_auto = ligne_gain_auto.active;
        config.gain = ligne_gain.value;
        config.squelch = (int) ligne_squelch.value;
        config.ppm = (int) ligne_ppm.value;
        config.volume = curseur_volume.get_value ();
    }

    private void actualiser_ui () {
        uint mode = ligne_mode.selected;
        if (mode >= Mode.tous ().length) {
            return;
        }
        var etat = EtatLecture.pour (en_ecoute);
        etiquette_frequence.label = formater_frequence (ligne_frequence.value);
        etiquette_etat.label = "%s - %s".printf (etat.texte, Mode.tous ()[mode].libelle);
        contenu_lecture.icon_name = etat.icone;
        contenu_lecture.label = etat.libelle;
        foreach (var autre in new bool[] { true, false }) {
            bouton_lecture.remove_css_class (EtatLecture.pour (autre).style);
        }
        bouton_lecture.add_css_class (etat.style);
    }

    private void demarrer () {
        lire_reglages ();
        en_ecoute = recepteur.demarrer (config);
        actualiser_ui ();
    }

    private void arreter () {
        recepteur.arreter ();
        en_ecoute = false;
        vumetre.value = 0;
        actualiser_ui ();
    }

    private void annuler_relance () {
        if (id_relance != 0) {
            Source.remove (id_relance);
            id_relance = 0;
        }
    }

    private void favoris_modifies () {
        enregistrer_config (config);
        reconstruire_favoris ();
    }

    private void reglage_modifie () {
        actualiser_ui ();
        if (!en_ecoute) {
            return;
        }
        // Regroupe les changements rapides (molette, flèches) en une seule relance
        annuler_relance ();
        id_relance = Timeout.add (DELAI_RELANCE_MS, relance_differee);
    }

    // Rappels déclarés dans fenetre.blp
    [GtkCallback (name = "_sur_clic_lecture")]
    private void sur_clic_lecture (Gtk.Button bouton) {
        if (en_ecoute) {
            arreter ();
        } else {
            demarrer ();
        }
    }

    [GtkCallback (name = "_sur_volume")]
    private void sur_volume (Gtk.Range curseur) {
        recepteur.volume = curseur.get_value ();
    }

    [GtkCallback (name = "_sur_ajout_favori")]
    private void sur_ajout_favori (Gtk.Button bouton) {
        double frequence = arrondir (ligne_frequence.value, 4);
        int mode = (int) ligne_mode.selected;
        foreach (var favori in config.favoris) {
            if (favori.frequence == frequence && favori.mode == mode) {
                return;
            }
        }
        config.favoris.add (new Favori (frequence, mode,
                                        formater_ascii ("%g", frequence) + " MHz"));
        config.favoris.sort ((a, b) => (int) (a.frequence > b.frequence) - (int) (a.frequence < b.frequence));
        favoris_modifies ();
    }

    [GtkCallback (name = "_sur_frequence_modifie")]
    private void sur_frequence_modifie (Object objet, ParamSpec propriete) {
        reglage_modifie ();
    }

    [GtkCallback (name = "_sur_reglage_modifie")]
    private void sur_reglage_modifie (Object objet, ParamSpec propriete) {
        reglage_modifie ();
    }

    [GtkCallback (name = "_sur_fermeture")]
    private bool sur_fermeture (Gtk.Window fenetre) {
        annuler_relance ();
        recepteur.arreter ();
        lire_reglages ();
        enregistrer_config (config);
        return false;
    }

    // Autres rappels
    private bool relance_differee () {
        id_relance = 0;
        if (en_ecoute) {
            demarrer ();
        }
        return Source.REMOVE;
    }

    private void sur_niveau (double valeur) {
        vumetre.value = en_ecoute ? valeur : 0;
    }

    private void sur_erreur (string message) {
        if (en_ecoute) {
            arreter ();
        }
        notifications.add_toast (new Adw.Toast ("Erreur : %s".printf (message)) {
            timeout = 6,
        });
    }

    private void sur_renommage_favori (Adw.EntryRow ligne, Favori favori) {
        favori.nom = ligne.text;
        enregistrer_config (config);
    }

    private void sur_accord_favori (Favori favori) {
        ligne_mode.selected = favori.mode;
        ligne_frequence.value = favori.frequence;
        if (!en_ecoute) {
            demarrer ();
        }
        onglets.visible_child_name = ONGLET_RADIO;
    }

    private void sur_suppression_favori (Favori favori) {
        config.favoris.remove (favori);
        favoris_modifies ();
    }
}

