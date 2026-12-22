# What the simulator capture runs (GitHub Actions and Codemagic both read this file).
#   CAPTURE_TESTS  the UI tests to run (comma-separated -only-testing identifiers; empty runs all).
#   SIM_KEYBOARDS  the phone's keyboards, set before the tests (iOS keyboard IDs).

# All tests run. To run only some, list them here; for example the keyboard tests:
# NeuralKeyUITests/ScreenCaptureTests/test06InAppKeyboard,NeuralKeyUITests/ScreenCaptureTests/test07KeyboardDesignStates,NeuralKeyUITests/ScreenCaptureTests/test09NeuralKeyKeyboardExtension,NeuralKeyUITests/ScreenCaptureTests/test10KeyboardTour,NeuralKeyUITests/ScreenCaptureTests/test11ExtensionMatchesDesign,NeuralKeyUITests/ScreenCaptureTests/test12KeyTouchAreasCoverGaps,NeuralKeyUITests/ScreenCaptureTests/test13WordPrediction,NeuralKeyUITests/ScreenCaptureTests/test17ImproveFlow,NeuralKeyUITests/ScreenCaptureTests/test18ImproveLive,NeuralKeyUITests/ScreenCaptureTests/test19ExtensionImprove,NeuralKeyUITests/ScreenCaptureTests/test20ImproveAddTone,NeuralKeyUITests/ScreenCaptureTests/test21TranslateFlow,NeuralKeyUITests/ScreenCaptureTests/test22KeyboardLanguages,NeuralKeyUITests/ScreenCaptureTests/test23ClipboardFlow
: "${CAPTURE_TESTS=}"  # empty: every test (all features, with the language keyboards and look tests)

# One native keyboard per app language, and the Neural Key keyboard (its globe button switches
# between its languages), to compare them.
: "${SIM_KEYBOARDS=en_US@sw=QWERTY;hw=Automatic,es_ES@sw=QWERTY-Spanish;hw=Automatic,pt_BR@sw=QWERTY;hw=Automatic,de_DE@sw=QWERTZ-German;hw=Automatic,fr_FR@sw=AZERTY-French;hw=Automatic,ru_RU@sw=Russian;hw=Automatic,ar@sw=Arabic;hw=Automatic,hi@sw=Hindi;hw=Automatic,ur@sw=Urdu;hw=Automatic,zh_Hans-Pinyin@sw=Pinyin-Simplified;hw=Automatic,emoji@sw=Emoji,com.neuralkey.app.ai.keyboard.keyboard}"

export CAPTURE_TESTS SIM_KEYBOARDS
