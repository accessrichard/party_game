import './canvas.css'
import { Socket } from "phoenix"

const socket = new Socket(socketUrl ?? '/socket');
socket.connect();

let channel = socket.channel("canvas:J")

channel.join()
  .receive("ok", resp => {
    console.log("Joined to Example Channel!!", resp)
  })
  .receive("error", resp => { console.log("Unable to join", resp) })



function formatTime(seconds) {
  const time = new Date(seconds * 1000).toISOString();
  return time.substring(11, 19);
}

function getDateDiff(startDate) {
  return Math.round((new Date() - startDate) / 1000);
}

function displayTimer(startDate, el, countDownTime = 0, cb) {
  const interval = setInterval(() => {
    const time = countDownTime === 0
      ? getDateDiff(startDate)
      : countDownTime - getDateDiff(startDate);

    if (time <= 0) {
      clearInterval(interval)
      cb && cb();
    }

    el.textContent = formatTime(time);

  }, 1000);

  return interval;
}

function toHex(rgb) {
  [r, g, b] = rgb.replace(/[^\d,]/g, '').split(',')
  return "#" + (1 << 24 | r << 16 | g << 8 | b).toString(16).slice(1);
}

window.onload = function () {
  const store = {

    drawing: [],
    displays: [],
    mouseMove: [],
    isDrawing: false,
    isColorShared: false,
    strokeStyle: 'black',

    reset: function () {
      this.mouseMove = [];
      this.drawing = [];
      this.isDrawing = false;
    }
  }

  const canvas = document.getElementById("paint-canvas");
  canvas.width = canvasWidth();
  canvas.height = canvasHeight();

  const context = canvas.getContext("2d");
  context.strokeStyle = 'black';
  context.lineWidth = 2;

  const display = { id: Math.random() * 1000, display: { width: canvas.width, height: canvas.height } };

  channel.push("resize", display)
  channel.on("resize", (resizing) => resize(resizing, store.displays, canvas));
  channel.on("commands", (resp) => onCommands(resp.commands));
  channel.on("word", (word) => onWord(word));
  channel.on("handle_game_server_error", (timeout => onTimeout(timeout)));
  channel.on("presence_state", (state) => onPresenceState(state));
  channel.on("handle_join", (join) => onHandleJoin(join));

  canvas.addEventListener('mousedown', mouseDown);
  canvas.addEventListener('mousemove', mouseMove);
  canvas.addEventListener('mouseup', mouseUp);

  let colors = document.getElementsByClassName('color-button');
  Array.from(colors).forEach((color) => {
    color.addEventListener('click', onColorClick);
  });

  function syncColors() {
    if (store.isColorShared) {
      context.strokeStyle = strokeStyle;
      return;
    }

    Array.from(colors).forEach((color) => {
      let colorButton = window.getComputedStyle(color).backgroundColor;
      if (toHex(colorButton) === context.strokeStyle) {
        onColorClick({ target: color })
      }
    });
  }

  let saveButton = document.getElementById('save');
  saveButton.addEventListener('click', save);

  let clearButton = document.getElementById('clear');
  clearButton.addEventListener('click', clear);

  let nextButton = document.getElementById('next');
  nextButton.addEventListener('click', next);

  let backButton = document.getElementById('back');
  backButton.addEventListener('click', back);

  let startButton = document.getElementById('start');
  startButton.addEventListener('click', start);

  function canvasWidth() {
    return window.innerWidth - (window.innerWidth * .02);
  }

  function canvasHeight() {
    return window.innerHeight - (window.innerHeight * .45);
  }

  function onColorClick(event) {
    let color = window.getComputedStyle(event.target).backgroundColor;
    Array.from(colors).forEach((color) => { color.classList.remove("active") });
    event.target.classList.add("active");
    store.drawing.push({ command: "strokeStyle", value: color, op: "assign" });
    context.strokeStyle = color || store.strokeStyle;
  }

  function resize(resizing, displays, canvas) {
    let existing = displays.find(x => x.id === resizing.id);
    if (existing) {
      existing.display.width = resizing.display.width;
      existing.display.height = resizing.display.height;
    } else {
      displays.push(resizing)
    }

    let minWidth = Math.min.apply(Math, displays.map(function (o) { return o.display.width; }));
    let minHeight = Math.min.apply(Math, displays.map(function (o) { return o.display.height; }));
    var elem = document.getElementById("canvas-overlay")
    elem.style.width = Math.min(minWidth, canvas.width) + "px";
    elem.style.height = Math.min(minHeight, canvas.height) + "px";
    //    resize clears out the canvas so has to be done on init
    //    canvas.height =  Math.min(minHeight, canvas.height)
    //    canvas.width = Math.min(minWidth, canvas.width)
    elem.style.display = "block"
  }

  function onWord(word) {
    document.getElementById("word-game").textContent = ` Draw: ${word.word}`;
  }

  function onTimeout() {
    //alert("The server has timed out. Please start again.");
    console.log("NotImplemented - Timeout Event")
  }

  function onPresenceState(state){
    console.log("NotImplemented - onPresenceState");
  }

  function onHandleJoin(join){
    console.log("NotImplemented - onHandleJoin");
  }

  function onCommands(commands) {

    store.strokeStyle = context.strokeStyle;

    commands.forEach(command => onCommand(command));

    syncColors();
  }

  const VALID_COLOR_REGEX = /^(?:#[0-9a-fA-F]{3,8}|rgb\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*\))$/;
  const isValidCoord = (n) => typeof n === "number" && Number.isFinite(n) && n >= -10000 && n <= 10000;

  function onCommand(command) {
    if (!command || typeof command !== "object") {
      return;
    }

    switch (command.command) {
      case "strokeStyle":
        if (typeof command.value === "string" && VALID_COLOR_REGEX.test(command.value)) {
          context.strokeStyle = command.value;
        }
        break;
      case "resize":
        if (command.value && typeof command.value === "object" && command.value.display
            && isValidCoord(command.value.display.width) && isValidCoord(command.value.display.height)) {
          resize(command.value, store.displays, canvas);
        }
        break;
      case "beginPath":
        context.beginPath();
        break;
      case "moveTo":
        if (Array.isArray(command.value) && command.value.length === 2
            && isValidCoord(command.value[0]) && isValidCoord(command.value[1])) {
          context.moveTo(command.value[0], command.value[1]);
        }
        break;
      case "lineTo":
        if (Array.isArray(command.value)) {
          command.value.slice(0, 2000).forEach((val) => {
            if (Array.isArray(val) && val.length === 2
                && isValidCoord(val[0]) && isValidCoord(val[1])) {
              context.lineTo(val[0], val[1]);
            }
          });
        }
        break;
      case "stroke":
        context.stroke();
        break;
      case "clearRect":
        context.clearRect(0, 0, canvas.width, canvas.height);
        break;
      default:
        break;
    }
  }

  function mouseDown(event) {
    store.isDrawing = true;

    context.beginPath();
    store.drawing.push({ command: "strokeStyle", value: context.strokeStyle, op: "assign" });
    store.drawing.push({ command: "beginPath", value: null, op: "function" });

    context.moveTo(event.layerX, event.layerY);
    store.drawing.push({ command: "moveTo", value: [event.layerX, event.layerY], op: "function" });
  }

  function mouseMove(event) {
    if (store.isDrawing) {
      store.mouseMove.push([event.layerX, event.layerY])
      context.lineTo(event.layerX, event.layerY);
      context.stroke();
    }
  }

  function mouseUp() {
    store.drawing.push({ command: "lineTo", value: store.mouseMove, op: "function" });
    store.drawing.push({ command: "stroke", value: null, op: "function" });
    store.drawing.push({ command: "resize", value: display, op: "function" })
    channel.push("commands", { commands: store.drawing })
    store.reset();
  }

  function back() {
    window.location.href = "/";
  }

  function next() {
    channel.push("word")
  }

  function start(opts) {
    displayTimer(new Date(), document.getElementById("timer"))
    channel.push("word")
  }

  function clear() {
    channel.push("commands", { commands: [{ command: "clearRect", value: [0, 0, canvas.width, canvas.height], op: "function" }] })
    context.clearRect(0, 0, canvas.width, canvas.height);
  }

  function save() {
    var imageName = prompt('Please enter image name');
    var canvasDataURL = canvas.toDataURL();
    var a = document.createElement('a');
    a.href = canvasDataURL;
    a.download = imageName || 'drawing';
    a.click();
  }
};
