import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class NoontideWatchApp extends Application.AppBase {
    private var _view as NoontideView?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        _view = new NoontideView();
        return [_view as NoontideView];
    }

    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        return [new NoontideSettingsMenu(), new NoontideSettingsDelegate(self)];
    }

    function onSettingsChanged() as Void {
        if (_view != null) {
            (_view as NoontideView).reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}

function getApp() as NoontideWatchApp {
    return Application.getApp() as NoontideWatchApp;
}
