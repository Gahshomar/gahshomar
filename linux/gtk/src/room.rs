//! A container that takes any width, tells when its width changes, and is as tall as its
//! child is at that width. A scrolled window also takes any width, but asks for the height
//! the child has when nothing wraps, and so cuts off its last rows when something does.
//!
//! `Room::text` is the same for one wrapping label, but as wide as its longest word at least.
//! Boxes ask a label how wide it must be for the height they have. With Persian and English
//! in one text the lines differ in height, and GTK (4.24) then answers with the width of the
//! whole text on one line, which sticks out. A Room answers with the same width at any height.

use gtk::glib;
use gtk::prelude::*;
use gtk::subclass::prelude::*;
use std::cell::{Cell, RefCell};

mod imp {
    use super::*;

    #[derive(Default)]
    pub struct Room {
        pub keep_min: Cell<bool>,
        pub width: Cell<i32>,
        pub on_width: RefCell<Option<Box<dyn Fn()>>>,
    }

    #[glib::object_subclass]
    impl ObjectSubclass for Room {
        const NAME: &'static str = "GahshomarRoom";
        type Type = super::Room;
        type ParentType = gtk::Widget;
    }

    impl ObjectImpl for Room {
        fn dispose(&self) {
            while let Some(c) = self.obj().first_child() {
                c.unparent();
            }
        }
    }

    impl WidgetImpl for Room {
        fn request_mode(&self) -> gtk::SizeRequestMode {
            gtk::SizeRequestMode::HeightForWidth
        }

        fn measure(&self, orientation: gtk::Orientation, for_size: i32) -> (i32, i32, i32, i32) {
            let Some(c) = self.obj().first_child() else { return (0, 0, -1, -1) };
            let (min, nat, _, _) = c.measure(gtk::Orientation::Horizontal, -1);
            if orientation == gtk::Orientation::Horizontal {
                return (if self.keep_min.get() { min } else { 0 }, nat, -1, -1);
            }
            let (h, nat_h, _, _) = c.measure(orientation, if for_size < 0 { nat } else { for_size.max(min) });
            (h, nat_h, -1, -1)
        }

        fn size_allocate(&self, width: i32, height: i32, _baseline: i32) {
            if let Some(c) = self.obj().first_child() {
                let w = width.max(c.measure(gtk::Orientation::Horizontal, -1).0);
                c.allocate(w, height.max(c.measure(gtk::Orientation::Vertical, w).0), -1, None);
            }
            if self.width.replace(width) != width {
                if let Some(f) = &*self.on_width.borrow() {
                    f();
                }
            }
        }
    }
}

glib::wrapper! {
    pub struct Room(ObjectSubclass<imp::Room>)
        @extends gtk::Widget,
        @implements gtk::Accessible, gtk::Buildable, gtk::ConstraintTarget;
}

impl Room {
    pub fn new(child: &impl IsA<gtk::Widget>) -> Self {
        let r: Self = glib::Object::new();
        r.set_overflow(gtk::Overflow::Hidden);
        child.set_parent(&r);
        r
    }

    pub fn text(label: &gtk::Label) -> Self {
        let r = Self::new(label);
        r.imp().keep_min.set(true);
        r
    }

    pub fn connect_width(&self, f: impl Fn() + 'static) {
        self.imp().on_width.replace(Some(Box::new(f)));
    }
}
