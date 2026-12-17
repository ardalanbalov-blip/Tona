# Kopior från Misoki

Tona är ett eget git-repo, skilt från Misoki-monorepot (ägarens beslut
2026-11-15, `docs/decisions/0001-tona-eget-repo.md`). Vänsterkolumnen är
sökvägar i Misoki-repot, mittenkolumnen sökvägar i det här repot. Misoki rörs
inte av arbetet i Tona; en rättning förs över för hand.

Allt nedan kommer från Misoki-repot, commit `2c4107c7`. Textfiler har en källrad överst
("Kopierad från Misoki", "Kopierad (utdrag) från Misoki" eller "Mönster från Misoki"). Filer i format
utan kommentarer (JSON, plist, ljud) och dokument som skrivs om står bara här. En bugg som rättas i en av
filerna kan behöva rättas i den andra appen också.

| Misoki | Tona | Not |
| --- | --- | --- |
| `Misoki/Core/Audio/RecordedMaskLoop.swift` | `Tona/Core/Audio/RecordedMaskLoop.swift` | källrad överst |
| `Misoki/Core/Audio/MaskV5/HearThroughEngine.swift` | `Tona/Core/Audio/RecordedMaskLoop.swift` | bara resampleCatmullRom (privat kopia, egen källrad ovanför funktionen) |
| `Misoki/Core/Audio/LabMaskSounds.swift` | `Tona/Core/Audio/LabMaskSounds.swift` | källrad överst |
| `Misoki/Core/Audio/MaskSounds.swift` | `Tona/Core/Audio/MaskSoundLibrary.swift` | källrad överst |
| `Misoki/Core/Audio/MaskingBackgroundSettings.swift` | `Tona/Core/Audio/SoundSettings.swift` | källrad överst |
| `Misoki/Core/Audio/HearThroughPlaybackLevel.swift` | `Tona/Core/Audio/LevelRamp.swift` | källrad överst |
| `Misoki/Core/Audio/MaskV5/HearThroughDynamics.swift` | `Tona/Core/Audio/PeakLimiter.swift` | källrad överst |
| `Misoki/Core/Audio/MaskV5/TriggerLevelMeter.swift` | `Tona/Core/Audio/BandLevelMeter.swift` | källrad överst |
| `Misoki/Core/Audio/MaskV5/TriggerLevelMeter.swift` | `Tona/Core/Audio/RoomLevelTap.swift` | mönster (bandfilter och medelkvadrat per block), källrad överst (M1) |
| `Misoki/Core/Audio/MaskV5/HearThroughEngine.swift` | `Tona/Core/Audio/SoundRenderer.swift` | mönster (låset runt renderblocket, källnoden), ingen kod kopierad, källrad överst (M1) |
| `Misoki/Core/Audio/MaskV5/MaskV5Controller.swift` | `Tona/Core/Audio/TonaAudioEngine.swift` | utdrag (sessionen, grafen, start och nedtagning), källrad överst (M1) |
| `Misoki/Core/Audio/MaskV5/MaskV5Controller.swift` | `Tona/Core/Audio/TonaAudioError.swift` | mönster (MaskV5ProductionError), källrad överst (M1) |
| `Misoki/Core/Audio/MaskV5/BackgroundLifecycleMonitor.swift` | `Tona/Core/Audio/BackgroundLifecycleMonitor.swift` | källrad överst |
| `Misoki/Core/Audio/InterruptionResume.swift` | `Tona/Core/Audio/InterruptionResume.swift` | källrad överst |
| `Misoki/Core/Audio/ListeningSpatialOutput.swift` | `Tona/Core/Audio/ListeningSpatialOutput.swift` | källrad överst |
| `Misoki/Core/Audio/ListeningSpatialMode.swift` | `Tona/Core/Audio/ListeningSpatialMode.swift` | källrad överst |
| `Misoki/Core/Audio/ListeningHeadTracker.swift` | `Tona/Core/Audio/ListeningHeadTracker.swift` | källrad överst |
| `Misoki/Core/Audio/ListeningHeadPose.swift` | `Tona/Core/Audio/ListeningHeadPose.swift` | källrad överst |
| `Misoki/Core/Audio/RoomSpeakerSettings.swift` | `Tona/Core/Audio/SpeakerSettings.swift` | källrad överst |
| `Misoki/Core/Audio/HeadphoneReturn.swift` | `Tona/Core/Audio/HeadphoneReturn.swift` | källrad överst |
| `Misoki/Core/Audio/MicSessionPolicy.swift` | `Tona/Core/Audio/MicSessionPolicy.swift` | källrad överst |
| `Misoki/Core/Audio/AutomaticMicrophone.swift` | `Tona/Core/Audio/AutomaticMicrophone.swift` | källrad överst |
| `Misoki/Core/Audio/AudioRouteLabController.swift` | `Tona/Core/Audio/OutputSafety.swift` | källrad överst |
| `Misoki/Core/Audio/MisoCrashGuard.h` | `Tona/Core/Audio/TonaCrashGuard.h` | källrad överst |
| `Misoki/Core/Audio/MisoCrashGuard.mm` | `Tona/Core/Audio/TonaCrashGuard.mm` | källrad överst |
| `Misoki/Misoki-Bridging-Header.h` | `Tona/Tona-Bridging-Header.h` | källrad överst |
| `Misoki/Core/Audio/ListeningBuildFeatures.swift` | `Tona/Core/Purchases/ListeningBuildFeatures.swift` | källrad överst |
| `Misoki/Core/Purchases/MisokiPlusStore.swift` | `Tona/Core/Purchases/TonaPlusStore.swift` | källrad överst |
| `Misoki/App/MisokiApp.swift` | `Tona/App/TonaApp.swift` | källrad överst |
| `Misoki/Features/Home/HomeRootView.swift` | `Tona/App/RootView.swift` | källrad överst |
| `Misoki/Features/Home/HomeTatamiView.swift` | `Tona/App/RootView.swift` | mönster (flikvärden: sidor som behålls efter första besöket, flikraden i safeAreaInset, döljs när tangentbordet är uppe); filen har HomeRootView:s källrad (M2) |
| `Misoki/Features/Home/HomeTatamiView.swift` | `Tona/Features/More/MoreView.swift`, `Tona/Features/More/AboutView.swift` | mönster för några rader (Mer:s språkrad och utseendeväljare, versionsraden), ingen kod kopierad, ingen källrad (M2) |
| `Misoki/Features/Home/MoreLanguageView.swift` | `Tona/Features/More/MoreLanguageView.swift` | källrad överst (M2) |
| `Misoki/Features/Onboarding/OnboardingScreen.swift` | `Tona/Features/Onboarding/OnboardingView.swift` | mönster (sidramen: toppraden, bläddrade sidor, prickarna, kapselknappen, rutten som följs för hörlurarna), källrad överst (M2) |
| `Misoki/DesignSystem/MisokiTheme.swift` | `Tona/DesignSystem/TonaTheme.swift` | källrad överst |
| `Misoki/DesignSystem/MisokiComponents.swift` | `Tona/DesignSystem/TonaComponents.swift` | källrad överst |
| `Misoki/DesignSystem/MisokiVolumeSlider.swift` | `Tona/DesignSystem/TonaVolumeSlider.swift` | källrad överst |
| `Misoki/Core/Domain/AppLanguage.swift` | `Tona/Core/Domain/AppLanguage.swift` | källrad överst |
| `Misoki/Utilities/Haptics.swift` | `Tona/Utilities/Haptics.swift` | källrad överst |
| `Misoki/Utilities/MisokiLog.swift` | `Tona/Utilities/TonaLog.swift` | källrad överst |
| `Misoki/Resources/Soundscapes/Background/forest_rain.m4a` | `Tona/Resources/Soundscapes/Background/forest_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Background/heavy_rain.m4a` | `Tona/Resources/Soundscapes/Background/heavy_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Background/jungle_rain.m4a` | `Tona/Resources/Soundscapes/Background/jungle_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Background/light_rain.m4a` | `Tona/Resources/Soundscapes/Background/light_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Background/night_forest.m4a` | `Tona/Resources/Soundscapes/Background/night_forest.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Background/rain.m4a` | `Tona/Resources/Soundscapes/Background/rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Background/windy_sea.m4a` | `Tona/Resources/Soundscapes/Background/windy_sea.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/breath_01_leaves.m4a` | `Tona/Resources/Soundscapes/Masks/breath_01_leaves.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/breath_02_shore.m4a` | `Tona/Resources/Soundscapes/Masks/breath_02_shore.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/breath_03_soft_rain.m4a` | `Tona/Resources/Soundscapes/Masks/breath_03_soft_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/chew_01_soft_rain.m4a` | `Tona/Resources/Soundscapes/Masks/chew_01_soft_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/chew_02_stream.m4a` | `Tona/Resources/Soundscapes/Masks/chew_02_stream.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/chew_03_leaves.m4a` | `Tona/Resources/Soundscapes/Masks/chew_03_leaves.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/cough_01_waterfall.m4a` | `Tona/Resources/Soundscapes/Masks/cough_01_waterfall.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/cough_02_stream.m4a` | `Tona/Resources/Soundscapes/Masks/cough_02_stream.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/cough_03_window_rain.m4a` | `Tona/Resources/Soundscapes/Masks/cough_03_window_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/masks.json` | `Tona/Resources/Soundscapes/Masks/masks.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/sneeze_01_soft_rain.m4a` | `Tona/Resources/Soundscapes/Masks/sneeze_01_soft_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/sneeze_02_waterfall.m4a` | `Tona/Resources/Soundscapes/Masks/sneeze_02_waterfall.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/sneeze_03_window_rain.m4a` | `Tona/Resources/Soundscapes/Masks/sneeze_03_window_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/sniff_01_soft_rain.m4a` | `Tona/Resources/Soundscapes/Masks/sniff_01_soft_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/sniff_02_leaves.m4a` | `Tona/Resources/Soundscapes/Masks/sniff_02_leaves.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/sniff_03_window_rain.m4a` | `Tona/Resources/Soundscapes/Masks/sniff_03_window_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/throat_clear_01_stream.m4a` | `Tona/Resources/Soundscapes/Masks/throat_clear_01_stream.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/throat_clear_02_waterfall.m4a` | `Tona/Resources/Soundscapes/Masks/throat_clear_02_waterfall.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Masks/throat_clear_03_window_rain.m4a` | `Tona/Resources/Soundscapes/Masks/throat_clear_03_window_rain.m4a` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/117618.mp3` | `Tona/Resources/SoundLab/117618.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/133099.mp3` | `Tona/Resources/SoundLab/133099.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/146436.mp3` | `Tona/Resources/SoundLab/146436.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/158692.mp3` | `Tona/Resources/SoundLab/158692.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/161083.mp3` | `Tona/Resources/SoundLab/161083.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/165331.mp3` | `Tona/Resources/SoundLab/165331.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/166014.mp3` | `Tona/Resources/SoundLab/166014.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/168651.mp3` | `Tona/Resources/SoundLab/168651.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/182011.mp3` | `Tona/Resources/SoundLab/182011.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/191454.mp3` | `Tona/Resources/SoundLab/191454.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/192353.mp3` | `Tona/Resources/SoundLab/192353.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/195355.mp3` | `Tona/Resources/SoundLab/195355.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/20350.mp3` | `Tona/Resources/SoundLab/20350.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/206065.mp3` | `Tona/Resources/SoundLab/206065.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/211624.mp3` | `Tona/Resources/SoundLab/211624.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/218354.mp3` | `Tona/Resources/SoundLab/218354.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/218524.mp3` | `Tona/Resources/SoundLab/218524.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/231536.mp3` | `Tona/Resources/SoundLab/231536.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/237999.mp3` | `Tona/Resources/SoundLab/237999.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/239639.mp3` | `Tona/Resources/SoundLab/239639.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/251233.mp3` | `Tona/Resources/SoundLab/251233.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/263885.mp3` | `Tona/Resources/SoundLab/263885.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/263996.mp3` | `Tona/Resources/SoundLab/263996.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/278903.mp3` | `Tona/Resources/SoundLab/278903.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/316781.mp3` | `Tona/Resources/SoundLab/316781.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/329546.mp3` | `Tona/Resources/SoundLab/329546.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/338115.mp3` | `Tona/Resources/SoundLab/338115.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/361704.mp3` | `Tona/Resources/SoundLab/361704.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/361891.mp3` | `Tona/Resources/SoundLab/361891.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/363721.mp3` | `Tona/Resources/SoundLab/363721.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/382286.mp3` | `Tona/Resources/SoundLab/382286.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/383344.mp3` | `Tona/Resources/SoundLab/383344.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/394678.mp3` | `Tona/Resources/SoundLab/394678.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/39664.mp3` | `Tona/Resources/SoundLab/39664.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/400900.mp3` | `Tona/Resources/SoundLab/400900.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/408514.mp3` | `Tona/Resources/SoundLab/408514.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/420557.mp3` | `Tona/Resources/SoundLab/420557.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/433690.mp3` | `Tona/Resources/SoundLab/433690.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/435074.mp3` | `Tona/Resources/SoundLab/435074.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/435147.mp3` | `Tona/Resources/SoundLab/435147.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/436129.mp3` | `Tona/Resources/SoundLab/436129.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/437337.mp3` | `Tona/Resources/SoundLab/437337.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/443338.mp3` | `Tona/Resources/SoundLab/443338.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/449952.mp3` | `Tona/Resources/SoundLab/449952.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/451225.mp3` | `Tona/Resources/SoundLab/451225.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/454340.mp3` | `Tona/Resources/SoundLab/454340.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/455732.mp3` | `Tona/Resources/SoundLab/455732.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/455820.mp3` | `Tona/Resources/SoundLab/455820.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/456092.mp3` | `Tona/Resources/SoundLab/456092.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/460416.mp3` | `Tona/Resources/SoundLab/460416.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/462095.mp3` | `Tona/Resources/SoundLab/462095.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/470600.mp3` | `Tona/Resources/SoundLab/470600.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/474288.mp3` | `Tona/Resources/SoundLab/474288.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/476851.mp3` | `Tona/Resources/SoundLab/476851.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/478414.mp3` | `Tona/Resources/SoundLab/478414.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/483573.mp3` | `Tona/Resources/SoundLab/483573.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/486234.mp3` | `Tona/Resources/SoundLab/486234.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/488032.mp3` | `Tona/Resources/SoundLab/488032.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/501243.mp3` | `Tona/Resources/SoundLab/501243.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/504930.mp3` | `Tona/Resources/SoundLab/504930.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/509950.mp3` | `Tona/Resources/SoundLab/509950.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/515859.mp3` | `Tona/Resources/SoundLab/515859.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/522299.mp3` | `Tona/Resources/SoundLab/522299.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/541117.mp3` | `Tona/Resources/SoundLab/541117.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/556932.mp3` | `Tona/Resources/SoundLab/556932.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/564436.mp3` | `Tona/Resources/SoundLab/564436.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/567356.mp3` | `Tona/Resources/SoundLab/567356.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/578803.mp3` | `Tona/Resources/SoundLab/578803.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/578805.mp3` | `Tona/Resources/SoundLab/578805.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/629136.mp3` | `Tona/Resources/SoundLab/629136.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/683096.mp3` | `Tona/Resources/SoundLab/683096.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/685256.mp3` | `Tona/Resources/SoundLab/685256.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/699895.mp3` | `Tona/Resources/SoundLab/699895.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/735855.mp3` | `Tona/Resources/SoundLab/735855.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/808032.mp3` | `Tona/Resources/SoundLab/808032.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/827530.mp3` | `Tona/Resources/SoundLab/827530.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/SoundLab/98794.mp3` | `Tona/Resources/SoundLab/98794.mp3` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Soundscapes/Lab/lab.json` | `Tona/Resources/Soundscapes/Lab/lab.json` | utan källrad (JSON); about-texten omskriven |
| `Misoki/Resources/Soundscapes/Lab/CREDITS.txt` | `Tona/Resources/Soundscapes/Lab/CREDITS.txt` | källrad överst |
| `docs/misoki/third-party/MaskingSounds-NOTICE.txt` | `docs/third-party/MaskingSounds-NOTICE.txt` | källrad överst |
| `Misoki/Resources/Assets.xcassets/AccentColor.colorset/Contents.json` | `Tona/Resources/Assets.xcassets/AccentColor.colorset/Contents.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Assets.xcassets/Contents.json` | `Tona/Resources/Assets.xcassets/Contents.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json` | `Tona/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/PrivacyInfo.xcprivacy` | `Tona/Resources/PrivacyInfo.xcprivacy` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Misoki.entitlements` | `Tona/Resources/Tona.entitlements` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/InfoPlist.xcstrings` | `Tona/Resources/InfoPlist.xcstrings` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Resources/Localizable.xcstrings` | `Tona/Resources/Localizable.xcstrings` | utdrag: översättningarna återanvända, utan källrad (JSON) |
| `Misoki/Scripts/localization_audit.py` | `Tona/Scripts/localization_audit.py` | källrad överst |
| `Misoki/Scripts/localization_audit.json` | `Tona/Scripts/localization_audit.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Scripts/test_localization_audit.py` | `Tona/Scripts/test_localization_audit.py` | källrad överst |
| `Misoki/Scripts/settings_keys.json` | `Tona/Scripts/settings_keys.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Scripts/test_settings_keys.py` | `Tona/Scripts/test_settings_keys.py` | källrad överst |
| `Misoki/Scripts/concurrency_escapes.json` | `Tona/Scripts/concurrency_escapes.json` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/Scripts/test_concurrency_escapes.py` | `Tona/Scripts/test_concurrency_escapes.py` | källrad överst |
| `Misoki/Scripts/test_bundle_contents_guard.py` | `Tona/Scripts/test_excluded_subsystems.py` | källrad överst |
| `Misoki/project.yml` | `Tona/project.yml` | källrad överst |
| `scripts/gen_pbxproj.py` | `scripts/gen_pbxproj.py` | källrad överst |
| `fastlane/Fastfile` | `fastlane/Fastfile` | källrad överst |
| `fastlane/Appfile` | `fastlane/Appfile` | källrad överst |
| `Gemfile` | `Gemfile` | källrad överst |
| `.ruby-version` | `.ruby-version` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `.github/workflows/deploy-misoki.yml` | `.github/workflows/deploy-tona.yml` | källrad överst |
| `.github/workflows/safe-audio-concealment.yml` | `.github/workflows/tona-tests.yml` | källrad överst |
| `.gitignore` | `.gitignore` | källrad överst |
| `.gitattributes` | `.gitattributes` | källrad överst |
| `AGENTS.md` | `AGENTS.md` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `Misoki/AGENTS.md` | `Tona/AGENTS.md` | utan källrad (format utan kommentarer, binärt eller dokument som skrivs om) |
| `MisokiTests/AppLanguageTests.swift` | `TonaTests/AppLanguageTests.swift` | källrad överst |
| `MisokiTests/HearThroughDynamicsTests.swift` | `TonaTests/PeakLimiterTests.swift` | källrad överst |
| `MisokiTests/MisokiPlusRulesTests.swift` | `TonaTests/TonaPlusRulesTests.swift` | källrad överst |
| `Misoki/Widgets/Shared/MisokiWidgetState.swift` | `Tona/Widgets/Shared/TonaWidgetState.swift` | mönster (App Group-tillståndet, valfria fält, laddning som tål trasiga värden), källrad överst (M3) |
| `Misoki/Widgets/Shared/MisokiActivityAttributes.swift` | `Tona/Widgets/Shared/TonaActivityAttributes.swift` | mönster, källrad överst (M3) |
| `Misoki/Widgets/Shared/MisokiActivityIntents.swift` | `Tona/Widgets/Shared/TonaActivityIntents.swift` | utdrag: bara Stoppa (Jag talar borttagen), källrad överst (M3) |
| `Misoki/Widgets/Shared/MisokiControlIntent.swift` | `Tona/Widgets/Shared/TonaControlIntent.swift` | mönster (SetValueIntent i båda målen), källrad överst (M3) |
| `Misoki/Features/Home/MisokiIntents.swift` | `Tona/Widgets/Shared/TonaModeOption.swift` | mönster (MisokiModeOption som AppEnum med bokstavliga visningsnamn), källrad överst (M3) |
| `Misoki/Features/Home/MisokiIntents.swift` | `Tona/App/Intents/TonaIntents.swift` | mönster (start-, stopp- och växlingsintenten), källrad överst (M3) |
| `Misoki/Features/Home/MisokiIntents.swift` | `Tona/App/Intents/TonaShortcuts.swift` | mönster (AppShortcutsProvider), källrad överst (M3) |
| `Misoki/Features/Home/MisokiIntents.swift` | `Tona/App/TonaCommands.swift` | mönster för `publishWidgetState` (ListeningCommands, rad 241-250); filen är ny sedan M2 och har ingen källrad (M3) |
| `Misoki/Features/Home/ProtectionLiveActivity.swift` | `Tona/App/TonaLiveActivityController.swift` | mönster (start, uppdatering högst en gång i sekunden, hjärtslag och inaktuellt datum), källrad överst (M3) |
| `Misoki/Widgets/Extension/MisokiWidgetBundle.swift` | `Tona/Widgets/Extension/TonaWidgetBundle.swift` | mönster, källrad överst (M3) |
| `Misoki/Widgets/Extension/MisokiControl.swift` | `Tona/Widgets/Extension/TonaControl.swift` | mönster (två kontroller, Ditt ljud och Det tjuter nu), källrad överst (M3) |
| `Misoki/Widgets/Extension/MisokiLiveActivity.swift` | `Tona/Widgets/Extension/TonaLiveActivity.swift` | mönster (låsskärm och Dynamic Island, nedräkning i stället för antal), källrad överst (M3) |
| `Misoki/Widgets/Extension/MisokiLockScreenWidget.swift` | `Tona/Widgets/Extension/TonaLockScreenWidget.swift` | mönster, källrad överst (M3) |
| `Misoki/Widgets/Extension/PrivacyInfo.xcprivacy` | `Tona/Widgets/Extension/PrivacyInfo.xcprivacy` | oförändrad, utan källrad (format utan kommentarer) (M3) |
| `Misoki/Widgets/Extension/Localizable.xcstrings` | `Tona/Widgets/Extension/Localizable.xcstrings` | bara formatet; Misokis översättningar av Av, Stoppa och Stoppad återanvända, utan källrad (JSON) (M3) |
| `Misoki/Resources/AppShortcuts.xcstrings` | `Tona/Resources/AppShortcuts.xcstrings` | bara formatet, alla fraser nya, utan källrad (JSON) (M3) |
| `Misoki/widgets.yml` | `Tona/project.yml` | mönster för målet TonaWidgets och appens tillägg (appgrupp, inbäddning, Live Activities) direkt i project.yml, utan include; filen har Misoki/project.yml:s källrad (M3) |
| `fastlane/Fastfile` (lane misoki), `.github/workflows/deploy-misoki.yml` | `fastlane/Fastfile`, `.github/workflows/deploy-tona.yml` | mönster för den andra profilen (widgettillägget) per mål; filerna har redan sina källrader (M3) |
| `MisokiTests/ProtectionLiveActivityTests.swift`, `MisokiTests/LiveActivityStaleTests.swift` | `TonaTests/TonaLiveActivityControllerTests.swift` | mönster, källrad överst (M3) |
| `Misoki/Features/Paywall/PaywallView.swift` | `Tona/Features/Paywall/PaywallView.swift` | utdrag (betalväggen och `codeRenewalTerms`; pilot, Learning, `PaywallOrb`, `HomeListeningMode`, `MisokiLinks` och `MisokiFlow` borttagna; ny topp, fördelar, provperiodsrad från StoreKit och villkorstext), källrad överst (M4) |
| `Misoki/Features/Paywall/PaywallView.swift` | `Tona/Features/Paywall/TonaPlusSection.swift` | utdrag (`MisokiPlusSection`: status, Hantera abonnemang, Återställ köp, Lös in kod), källrad överst (M4) |
| `Misoki/App/RootView.swift` | `Tona/App/RootView.swift` | mönster (betalväggen som overlay och de två låshanterarna, rad 15-42); filen har HomeRootView:s källrad (M4) |
| `Misoki/Features/Home/AboutMisoki.swift` | `Tona/App/TonaLinks.swift` | mönster (`MisokiLinks`, rad 50-60), ingen kod kopierad, ingen källrad (M4) |
| `Misoki/Features/Home/MisokiIntents.swift` | `Tona/App/AccessGate.swift`, `Tona/App/Intents/TonaIntents.swift` | mönster för vägran utan Plus (`StartRefusal.needsPlus`, rad 31-40); AccessGate är ny och har ingen källrad, TonaIntents.swift har redan sin (M4) |
| `Misoki/AppStore/<språk>/description.txt`, `promotional_text.txt`, `support.txt` (sv, en-US, de-DE, nl-NL, es-ES, fr-FR) | `Tona/AppStore/<språk>/` (samma tre filer) | mönster (bara uppbyggnaden), alla meningar nya, utan källrad (text som klistras in i App Store Connect) (M4) |
| `Misoki/AppStore/review_notes.txt` | `Tona/AppStore/review_notes.txt` | mönster, utan källrad (klistras in hel i App Store Connect) (M4) |
| `Misoki/AppStore/app_privacy.md` | `Tona/AppStore/app_privacy.md` | mönster, utan källrad (dokument som skrivs om) (M4) |
| `Misoki/AppStore/subscriptions.md` | `Tona/AppStore/subscriptions.md` | mönster, utan källrad (dokument som skrivs om) (M4) |
| `Misoki/AppStore/screenshots.md` | `Tona/AppStore/screenshots.md` | mönster, utan källrad (dokument som skrivs om) (M4) |
| `Misoki/AppStore/release_checklist.md` | `Tona/AppStore/release_checklist.md` | mönster, utan källrad (dokument som skrivs om) (M4) |
| `docs/go-live-testchecklista.md` | `docs/testchecklista.md` | mönster (bara uppbyggnaden; pilot och utvecklarläge borttagna), utan källrad (dokument som skrivs om) (M4) |
