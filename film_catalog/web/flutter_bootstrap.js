{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  onEntrypointLoaded: async (initializer) => {
    try {
      const runner = await initializer.initializeEngine();
      await runner.runApp();
      document.querySelector('#startup')?.remove();
    } catch (error) {
      window.showStartupError();
      console.error(error);
    }
  }
});
